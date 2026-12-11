package com.ce.config;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

/**
 * Local development: take everything from {@code app.redis.*} and {@code app.database.*}.
 */
@Component
@ConditionalOnProperty(prefix = "app.aws", name = "enabled", havingValue = "false")
public class LocalConnectionSettingsProvider implements ConnectionSettingsProvider {

    private final AppProperties props;

    public LocalConnectionSettingsProvider(AppProperties props) {
        this.props = props;
    }

    @Override
    public RedisSettings redis() {
        AppProperties.Redis r = props.redis();
        return new RedisSettings(r.host(), r.port(), r.password(), r.tls(), r.clusterMode());
    }

    @Override
    public DatabaseSettings database() {
        AppProperties.Database d = props.database();
        return new DatabaseSettings(d.jdbcUrl(), d.username(), d.password());
    }
}
