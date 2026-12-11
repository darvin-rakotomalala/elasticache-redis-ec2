package com.ce.config;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;
import org.springframework.util.StringUtils;
import com.ce.util.JsonSupport;

/**
 * Builds connection settings from what Terraform provisioned:
 * <ul>
 *   <li>Redis endpoint + port: SSM parameters (cluster configuration endpoint)</li>
 *   <li>Redis AUTH token: plain-string secret in Secrets Manager</li>
 *   <li>Aurora credentials: JSON secret {@code {username,password,engine,host,port,dbname}}</li>
 *   <li>Aurora writer endpoint: SSM parameter (falls back to the host inside the secret)</li>
 * </ul>
 */
@Component
@ConditionalOnProperty(prefix = "app.aws", name = "enabled", havingValue = "true", matchIfMissing = true)
public class AwsConnectionSettingsProvider implements ConnectionSettingsProvider {

    private static final Logger log = LoggerFactory.getLogger(AwsConnectionSettingsProvider.class);

    /**
     * Shape of the secret written by the Terraform "secrets" module.
     */
    record DbSecret(String username, String password, String engine, String host, Integer port, String dbname) {
    }

    private final AwsConfigSource source;
    private final AppProperties props;

    public AwsConnectionSettingsProvider(AwsConfigSource source, AppProperties props) {
        this.source = source;
        this.props = props;
    }

    @Override
    public RedisSettings redis() {
        AppProperties.Ssm ssm = props.aws().ssm();
        AppProperties.Secrets secrets = props.aws().secrets();

        String host = source.parameter(ssm.redisEndpoint()).trim();
        int port = Integer.parseInt(source.parameter(ssm.redisPort()).trim());
        String token = source.secret(secrets.redisAuthToken());   // used exactly as stored

        RedisSettings settings = new RedisSettings(host, port, token, props.redis().tls(), props.redis().clusterMode());
        log.info("Redis settings loaded from AWS: {}", settings);
        return settings;
    }

    @Override
    public DatabaseSettings database() {
        AppProperties.Ssm ssm = props.aws().ssm();
        DbSecret secret = JsonSupport.read(source.secret(props.aws().secrets().dbCredentials()), DbSecret.class);

        String host = StringUtils.hasText(ssm.dbWriterEndpoint())
                ? source.parameter(ssm.dbWriterEndpoint()).trim()
                : secret.host();
        int port = secret.port() != null ? secret.port() : 5432;

        // The password is passed to the pool separately (never inside the URL) because it contains special characters.
        String url = "jdbc:postgresql://%s:%d/%s?sslmode=%s"
                .formatted(host, port, secret.dbname(), props.database().sslMode());

        DatabaseSettings settings = new DatabaseSettings(url, secret.username(), secret.password());
        log.info("Database settings loaded from AWS: {}", settings);
        return settings;
    }
}
