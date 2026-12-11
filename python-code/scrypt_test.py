import redis
from redis.cluster import RedisCluster


# For Cluster Mode Disabled
def get_redis_connection():
    return redis.Redis(
        host='$local_elasticache_ep',
        port='$local_elasticache_ep_port',
        password='$local_auth_token',
        ssl=True,
        ssl_cert_reqs='required',
        decode_responses=True
    )


# Usage
redis_client = get_redis_connection()
redis_client.set('key', 'value-test')
value = redis_client.get('key')
print(f"Retrieved value: {value}")
