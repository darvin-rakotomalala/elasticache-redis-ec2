import os

import boto3
from redis.cluster import RedisCluster

CONFIG_FILE = "/etc/default/elasticache-app"
REQUIRED_KEYS = (
    "AWS_REGION",
    "local_elasticache_ep",
    "local_elasticache_ep_port",
    "local_auth_token",
)


def load_config(path=CONFIG_FILE):
    """Read KEY=VALUE lines written by user_data; environment variables override."""
    config = {}
    try:
        with open(path) as f:
            for line in f:
                line = line.strip()
                if line and not line.startswith("#") and "=" in line:
                    key, _, value = line.partition("=")
                    config[key.strip()] = value.strip()
    except FileNotFoundError:
        pass
    except PermissionError:
        raise SystemExit(
            f"Cannot read {path}. Add your user to the 'springboot' group "
            "(then log out/in) or run with sudo."
        )
    for key in REQUIRED_KEYS:
        if key in os.environ:
            config[key] = os.environ[key]
    missing = [k for k in REQUIRED_KEYS if not config.get(k)]
    if missing:
        raise SystemExit(f"Missing config values: {', '.join(missing)} (checked {path})")
    return config


def get_redis_connection():
    config = load_config()
    session = boto3.Session(region_name=config["AWS_REGION"])
    ssm = session.client("ssm")
    secrets = session.client("secretsmanager")

    host = ssm.get_parameter(Name=config["local_elasticache_ep"], WithDecryption=True)["Parameter"]["Value"]
    port = int(ssm.get_parameter(Name=config["local_elasticache_ep_port"], WithDecryption=True)["Parameter"]["Value"])
    password = secrets.get_secret_value(SecretId=config["local_auth_token"])["SecretString"]

    # Cluster mode enabled. If your cluster has cluster mode DISABLED, use
    # redis.Redis(host=..., port=..., password=..., ssl=True, decode_responses=True)
    return RedisCluster(
        host=host,
        port=port,
        password=password,
        ssl=True,
        decode_responses=True,
    )


if __name__ == "__main__":
    redis_client = get_redis_connection()
    redis_client.set("key", "value-test")
    print(f"Retrieved value: {redis_client.get('key')}")
    redis_client.close()
