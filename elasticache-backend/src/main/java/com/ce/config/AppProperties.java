package com.ce.config;

import java.time.Duration;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * Typed view of the {@code app.*} section of application.yml.
 */
@ConfigurationProperties(prefix = "app")
public record AppProperties(
        @DefaultValue Aws aws,
        @DefaultValue Redis redis,
        @DefaultValue Database database,
        @DefaultValue Cache cache,
        @DefaultValue Lab lab) {

    public record Aws(
            @DefaultValue("true") boolean enabled,
            @DefaultValue("us-east-1") String region,
            @DefaultValue Ssm ssm,
            @DefaultValue Secrets secrets) {
    }

    /**
     * Names of the SSM parameters created by the Terraform ssm_parameter module.
     */
    public record Ssm(String redisEndpoint, String redisPort, String dbWriterEndpoint) {
    }

    /**
     * Names of the Secrets Manager secrets created by the Terraform elasticache / secrets modules.
     */
    public record Secrets(String redisAuthToken, String dbCredentials) {
    }

    public record Redis(
            @DefaultValue("localhost") String host,
            @DefaultValue("6379") int port,
            String password,
            @DefaultValue("true") boolean tls,
            @DefaultValue("true") boolean clusterMode,
            @DefaultValue("2s") Duration commandTimeout) {
    }

    public record Database(
            String jdbcUrl,
            String username,
            String password,
            @DefaultValue("require") String sslMode,
            @DefaultValue("10") int poolSize) {
    }

    public record Cache(@DefaultValue("10m") Duration ttl) {
    }

    public record Lab(
            @DefaultValue("30s") Duration ttl,
            @DefaultValue("0s") Duration simulatedDbDelay) {
    }
}
