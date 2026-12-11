#!/bin/bash
############################################
# Amazon Linux 2023 user_data
# Order: config -> packages -> app user/dirs -> app config -> CloudWatch -> systemd
# Note: user_data itself runs only on first boot. The systemd units below are
# what re-fetch the JAR and start the app on every later boot (e.g. a warm pool).
############################################
set -euo pipefail
exec > >(tee -a /var/log/user-data.log) 2>&1

############################################
# 1. Configuration (keep in sync with the workflow variables)
############################################
S3_BUCKET="${artifact_bucket}"  # = jar_bucket_name
JAR_NAME="elasticache-backend.jar"
APP_DIR="/opt/app"
LOG_DIR="/var/log/app"
APP_USER="springboot"
AWS_REGION="${Region}"
APP_LOG_GROUP="${app_log_group}"

############################################
# 2. System packages (dnf; AL2023 has no apt/yum-specific steps needed)
############################################
dnf upgrade -y
dnf install -y \
  jq \
  postgresql16 \
  python3 \
  python3-pip \
  java-21-amazon-corretto-headless \
  amazon-cloudwatch-agent

echo "The region value is ${Region}"

# AWS CLI v2 is preinstalled on AL2023 (/usr/bin/aws); only install if missing
command -v aws >/dev/null 2>&1 || dnf install -y awscli-2

# Python libraries in an isolated venv instead of the system site-packages
python3 -m venv /opt/venv
/opt/venv/bin/pip install --no-cache-dir --upgrade pip
/opt/venv/bin/pip install --no-cache-dir redis boto3 psycopg2-binary

# SSM Agent ships with AL2023; make sure it is enabled and running
systemctl enable --now amazon-ssm-agent

############################################
# 3. Dedicated service user, directories and ElastiCache config for the Python scripts
############################################
id -u "$APP_USER" >/dev/null 2>&1 || \
  useradd --system --user-group --no-create-home --shell /sbin/nologin "$APP_USER"
install -d -o "$APP_USER" -g "$APP_USER" -m 0750 "$APP_DIR" "$LOG_DIR"

# Read by write_cache.py, read_cache.py and scrypt_test.py.
# Quoted heredoc: Terraform fills in the template variables at render time and
# bash does not expand anything in them. This must come AFTER the user/group
# exists, because of the chown below.
cat > /etc/default/elasticache-app << 'EOF'
AWS_REGION=${Region}
local_elasticache_ep=${elasticache_ep}
local_elasticache_ep_port=${elasticache_ep_port}
local_auth_token=${elasticache_auth_token}
EOF
chown root:"$APP_USER" /etc/default/elasticache-app
chmod 0640 /etc/default/elasticache-app

############################################
# 4. Application environment + JAR fetch script
############################################
cat > /etc/default/springboot-app << ENV
S3_BUCKET=$${S3_BUCKET}
JAR_NAME=$${JAR_NAME}
APP_DIR=$${APP_DIR}
APP_USER=$${APP_USER}
AWS_DEFAULT_REGION=$${AWS_REGION}
JAVA_OPTS=-Xmx512m -Xms256m -Dlogging.file.path=$${LOG_DIR}
ENV
chmod 0644 /etc/default/springboot-app

# Downloads the latest JAR; retries while IAM credentials / network settle.
# Downloads to a temp file first so a failed copy never replaces a good JAR.
# If S3 is unreachable but a JAR is already on disk, keep using that one.
cat > /usr/local/bin/fetch-app-jar.sh << 'SCRIPT'
#!/bin/bash
set -uo pipefail
dest="$${APP_DIR}/$${JAR_NAME}"
for i in $(seq 1 10); do
  if aws s3 cp --only-show-errors "s3://$${S3_BUCKET}/$${JAR_NAME}" "$${dest}.part"; then
    mv -f "$${dest}.part" "$${dest}"
    chown "$${APP_USER}:$${APP_USER}" "$${dest}"
    exit 0
  fi
  echo "JAR download failed (attempt $i), retrying..."
  sleep 10
done
rm -f "$${dest}.part"
[ -f "$${dest}" ] && exit 0
exit 1
SCRIPT
chmod 0755 /usr/local/bin/fetch-app-jar.sh

############################################
# 5. CloudWatch agent: application logs -> log group created by Terraform
############################################
cat > /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json << EOT
{
  "logs": {
    "logs_collected": {
      "files": {
        "collect_list": [
          {
            "file_path": "$${LOG_DIR}/*.log",
            "log_group_name": "$${APP_LOG_GROUP}",
            "log_stream_name": "{instance_id}",
            "retention_in_days": -1
          }
        ]
      }
    }
  }
}
EOT
/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config -m ec2 -s \
  -c file:/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json

############################################
# 6. systemd units (run on EVERY boot)
############################################
cat > /etc/systemd/system/springboot-app-fetch.service << 'UNIT'
[Unit]
Description=Fetch latest Spring Boot JAR from S3
After=network-online.target
Wants=network-online.target
Before=springboot-app.service

[Service]
Type=oneshot
RemainAfterExit=yes
TimeoutStartSec=300
EnvironmentFile=/etc/default/springboot-app
ExecStart=/usr/local/bin/fetch-app-jar.sh

[Install]
WantedBy=multi-user.target
UNIT

# Unquoted heredoc: $${APP_USER}/$${APP_DIR} are filled in now; \$ is left for systemd.
cat > /etc/systemd/system/springboot-app.service << UNIT
[Unit]
Description=Spring Boot + ElastiCache Redis application
Requires=springboot-app-fetch.service
After=springboot-app-fetch.service network-online.target

[Service]
User=$${APP_USER}
Group=$${APP_USER}
WorkingDirectory=$${APP_DIR}
EnvironmentFile=/etc/default/springboot-app
ExecStart=/usr/bin/java \$JAVA_OPTS -jar \$${APP_DIR}/\$${JAR_NAME}
SuccessExitStatus=143
Restart=on-failure
RestartSec=5
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=full
ProtectHome=true

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable springboot-app-fetch.service springboot-app.service
# If the JAR isn't in S3 yet (very first deploy), the app stays stopped until the workflow runs.
systemctl start springboot-app-fetch.service springboot-app.service \
  || echo "WARN: app not started (JAR missing from S3?); it will start on the next boot or deploy"
