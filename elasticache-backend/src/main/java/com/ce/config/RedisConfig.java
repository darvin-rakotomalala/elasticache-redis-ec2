package com.ce.config;

import java.time.Duration;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.data.redis.connection.RedisClusterConfiguration;
import org.springframework.data.redis.connection.RedisConnectionFactory;
import org.springframework.data.redis.connection.RedisPassword;
import org.springframework.data.redis.connection.RedisStandaloneConfiguration;
import org.springframework.data.redis.connection.lettuce.LettuceClientConfiguration;
import org.springframework.data.redis.connection.lettuce.LettuceConnectionFactory;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.util.StringUtils;
import io.lettuce.core.ClientOptions;
import io.lettuce.core.SocketOptions;
import io.lettuce.core.TimeoutOptions;
import io.lettuce.core.cluster.ClusterClientOptions;
import io.lettuce.core.cluster.ClusterTopologyRefreshOptions;

/**
 * Connection to Amazon ElastiCache for Redis.
 *
 * <p>The replication group is provisioned with cluster mode enabled, in-transit encryption
 * (required) and an AUTH token, so the client must: connect through the <b>configuration
 * endpoint</b> as a cluster, use TLS, and authenticate with the token.
 */
@Configuration(proxyBeanMethods = false)
public class RedisConfig {

    @Bean
    public LettuceConnectionFactory redisConnectionFactory(ConnectionSettingsProvider settingsProvider,
                                                           AppProperties props) {
        RedisSettings settings = settingsProvider.redis();
        Duration commandTimeout = props.redis().commandTimeout();

        SocketOptions socketOptions = SocketOptions.builder()
                .connectTimeout(Duration.ofSeconds(5))
                .keepAlive(true)
                .build();
        TimeoutOptions timeoutOptions = TimeoutOptions.enabled(commandTimeout);

        RedisPassword password = StringUtils.hasText(settings.authToken())
                ? RedisPassword.of(settings.authToken())
                : RedisPassword.none();

        if (settings.clusterMode()) {
            ClusterTopologyRefreshOptions topologyRefresh = ClusterTopologyRefreshOptions.builder()
                    .enablePeriodicRefresh(Duration.ofSeconds(60))   // pick up scaling / failover
                    .enableAllAdaptiveRefreshTriggers()
                    .build();

            ClientOptions clientOptions = ClusterClientOptions.builder()
                    .topologyRefreshOptions(topologyRefresh)
                    .validateClusterNodeMembership(false)
                    .socketOptions(socketOptions)
                    .timeoutOptions(timeoutOptions)
                    // When Redis is unreachable fail fast so the service can fall back to the database
                    .disconnectedBehavior(ClientOptions.DisconnectedBehavior.REJECT_COMMANDS)
                    .build();

            RedisClusterConfiguration cluster = new RedisClusterConfiguration();
            cluster.clusterNode(settings.host(), settings.port());   // configuration endpoint = seed node
            cluster.setPassword(password);
            cluster.setMaxRedirects(3);

            return new LettuceConnectionFactory(cluster, clientConfiguration(clientOptions, commandTimeout, settings.tls()));
        }

        ClientOptions clientOptions = ClientOptions.builder()
                .socketOptions(socketOptions)
                .timeoutOptions(timeoutOptions)
                .disconnectedBehavior(ClientOptions.DisconnectedBehavior.REJECT_COMMANDS)
                .build();

        RedisStandaloneConfiguration standalone = new RedisStandaloneConfiguration(settings.host(), settings.port());
        standalone.setPassword(password);

        return new LettuceConnectionFactory(standalone, clientConfiguration(clientOptions, commandTimeout, settings.tls()));
    }

    private static LettuceClientConfiguration clientConfiguration(ClientOptions options, Duration commandTimeout,
                                                                  boolean tls) {
        LettuceClientConfiguration.LettuceClientConfigurationBuilder builder = LettuceClientConfiguration.builder()
                .clientOptions(options)
                .commandTimeout(commandTimeout);
        return tls ? builder.useSsl().and().build() : builder.build();
    }

    /**
     * {@code RedisTemplate<String, String>} used by the cache layer.
     */
    @Bean
    public StringRedisTemplate stringRedisTemplate(RedisConnectionFactory connectionFactory) {
        return new StringRedisTemplate(connectionFactory);
    }
}
