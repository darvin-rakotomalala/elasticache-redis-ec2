import logging
import os

import boto3
from botocore.exceptions import ClientError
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


def main():
    config = load_config()
    session = boto3.Session(region_name=config["AWS_REGION"])
    auth_token = get_secret(session, config["local_auth_token"])
    elasticache_endpoint = get_elasticache_endpoint(session, config["local_elasticache_ep"])
    elasticache_port = get_elasticache_port(session, config["local_elasticache_ep_port"])
    read_from_redis_cluster(elasticache_endpoint, elasticache_port, auth_token)


def get_secret(session, secret_id):
    secret_client = session.client("secretsmanager")
    try:
        return secret_client.get_secret_value(SecretId=secret_id)
    except ClientError as e:
        raise e


def get_elasticache_endpoint(session, name):
    ssm_client = session.client("ssm")
    return ssm_client.get_parameter(Name=name, WithDecryption=True)


def get_elasticache_port(session, name):
    ssm_client = session.client("ssm")
    return ssm_client.get_parameter(Name=name, WithDecryption=True)


def read_from_redis_cluster(endpoint, port, auth):
    logging.basicConfig(level=logging.INFO)
    redis = RedisCluster(
        host=endpoint["Parameter"]["Value"],
        port=int(port["Parameter"]["Value"]),  # SSM returns a string
        decode_responses=True,
        ssl=True,
        password=auth["SecretString"],
    )
    if redis.ping():
        logging.info("Connected to Redis")
        city = redis.get("City")
        if city is None:
            print("No city has been written yet. Run write_cache.py first.")
        else:
            print(f"The city name entered is {city}")
    redis.close()


if __name__ == "__main__":
    main()
