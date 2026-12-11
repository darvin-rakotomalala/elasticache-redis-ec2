package com.ce.config;

/**
 * Resolved Redis connection settings. The AUTH token is never printed.
 */
public record RedisSettings(String host, int port, String authToken, boolean tls, boolean clusterMode) {

    @Override
    public String toString() {
        return "RedisSettings[host=" + host + ", port=" + port + ", tls=" + tls
                + ", clusterMode=" + clusterMode + ", authToken=****]";
    }
}
