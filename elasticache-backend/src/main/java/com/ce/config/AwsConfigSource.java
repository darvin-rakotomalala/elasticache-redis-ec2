package com.ce.config;

/**
 * Minimal read-only view of SSM Parameter Store and Secrets Manager (easy to fake in tests).
 */
public interface AwsConfigSource {

    /**
     * Value of the SSM parameter with exactly this name.
     */
    String parameter(String name);

    /**
     * SecretString of the secret with this name.
     */
    String secret(String secretId);
}
