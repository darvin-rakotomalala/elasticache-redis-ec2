package com.ce.config;

/**
 * Where the Redis and database connection settings come from: AWS (SSM + Secrets Manager) when
 * deployed, or plain application properties for local development.
 */
public interface ConnectionSettingsProvider {

    RedisSettings redis();

    DatabaseSettings database();
}
