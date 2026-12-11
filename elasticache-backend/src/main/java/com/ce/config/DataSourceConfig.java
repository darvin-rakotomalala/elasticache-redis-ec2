package com.ce.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import com.zaxxer.hikari.HikariConfig;
import com.zaxxer.hikari.HikariDataSource;

/**
 * Aurora PostgreSQL connection pool (credentials resolved by {@link ConnectionSettingsProvider}).
 */
@Configuration(proxyBeanMethods = false)
public class DataSourceConfig {

    @Bean
    public HikariDataSource dataSource(ConnectionSettingsProvider settingsProvider, AppProperties props) {
        DatabaseSettings settings = settingsProvider.database();

        HikariConfig config = new HikariConfig();
        config.setPoolName("persons-pool");
        config.setJdbcUrl(settings.jdbcUrl());
        config.setUsername(settings.username());
        config.setPassword(settings.password());
        config.setMaximumPoolSize(props.database().poolSize());
        config.setConnectionTimeout(10_000);
        return new HikariDataSource(config);
    }
}
