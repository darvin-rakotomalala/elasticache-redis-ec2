package com.ce;

import org.jspecify.annotations.NonNull;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;
import org.springframework.cache.annotation.EnableCaching;
import org.springframework.data.jpa.repository.config.EnableJpaAuditing;
import software.amazon.awssdk.services.sts.StsClient;
import software.amazon.awssdk.services.sts.model.GetCallerIdentityResponse;

@SpringBootApplication
@EnableCaching
@EnableJpaAuditing
@ConfigurationPropertiesScan
public class MainApplication implements ApplicationRunner {

    private static final Logger log = LoggerFactory.getLogger(MainApplication.class);

    @Autowired
    private StsClient stsClient;

    public static void main(String[] args) {
        SpringApplication.run(MainApplication.class, args);
    }

    @Override
    public void run(@NonNull ApplicationArguments args) throws Exception {
        log.info("############################   RUN   ############################");

        try {
            GetCallerIdentityResponse identity = stsClient.getCallerIdentity();
            log.info("##### Account: {}", identity.account());
            log.info("##### ARN: {}", identity.arn());
            log.info("##### User ID: {}", identity.userId());
        } catch (Exception e) {
            log.error("Credentials invalid: {}", e.getMessage());
        }
    }
}
