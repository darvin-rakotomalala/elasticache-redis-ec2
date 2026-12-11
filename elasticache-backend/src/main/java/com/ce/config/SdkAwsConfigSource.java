package com.ce.config;

import java.time.Duration;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;
import software.amazon.awssdk.core.client.config.ClientOverrideConfiguration;
import software.amazon.awssdk.core.exception.SdkException;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.secretsmanager.SecretsManagerClient;
import software.amazon.awssdk.services.secretsmanager.model.GetSecretValueRequest;
import software.amazon.awssdk.services.ssm.SsmClient;
import software.amazon.awssdk.services.ssm.model.GetParameterRequest;

/**
 * AWS SDK v2 implementation. Credentials come from the default provider chain, which on EC2 is the
 * instance profile. The instance role only allows {@code ssm:GetParameter(s)} and
 * {@code secretsmanager:GetSecretValue} on specific ARNs, so parameters are read one by one
 * (GetParametersByPath would be denied).
 */
@Component
@ConditionalOnProperty(prefix = "app.aws", name = "enabled", havingValue = "true", matchIfMissing = true)
public class SdkAwsConfigSource implements AwsConfigSource, AutoCloseable {

    private final SsmClient ssm;
    private final SecretsManagerClient secretsManager;

    public SdkAwsConfigSource(AppProperties props) {
        Region region = Region.of(props.aws().region());
        ClientOverrideConfiguration timeouts = ClientOverrideConfiguration.builder()
                .apiCallTimeout(Duration.ofSeconds(20))
                .apiCallAttemptTimeout(Duration.ofSeconds(5))
                .build();
        this.ssm = SsmClient.builder().region(region).overrideConfiguration(timeouts).build();
        this.secretsManager = SecretsManagerClient.builder().region(region).overrideConfiguration(timeouts).build();
    }

    @Override
    public String parameter(String name) {
        try {
            return ssm.getParameter(GetParameterRequest.builder().name(name).build()).parameter().value();
        } catch (SdkException e) {
            throw new IllegalStateException("Could not read SSM parameter '" + name + "': " + e.getMessage(), e);
        }
    }

    @Override
    public String secret(String secretId) {
        try {
            return secretsManager.getSecretValue(GetSecretValueRequest.builder().secretId(secretId).build())
                    .secretString();
        } catch (SdkException e) {
            throw new IllegalStateException("Could not read secret '" + secretId + "': " + e.getMessage(), e);
        }
    }

    @Override
    public void close() {
        ssm.close();
        secretsManager.close();
    }
}
