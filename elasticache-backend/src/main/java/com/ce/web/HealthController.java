package com.ce.web;

import java.sql.Connection;
import java.util.LinkedHashMap;
import java.util.Map;
import javax.sql.DataSource;

import org.springframework.data.redis.core.RedisTemplate;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class HealthController {

    private final RedisTemplate<String, String> redisTemplate;
    private final DataSource dataSource;

    public HealthController(RedisTemplate<String, String> redisTemplate, DataSource dataSource) {
        this.redisTemplate = redisTemplate;
        this.dataSource = dataSource;
    }

    /**
     * ALB target-group health check (health_check_path = /health, matcher 200-399).
     * Deliberately shallow: if Redis (a best-effort cache) is down, the instances must stay in service.
     */
    @GetMapping("/health")
    public Map<String, String> health() {
        return Map.of("status", "UP");
    }

    /**
     * Deep check of Redis and Aurora, for operators: 200 when both are reachable, otherwise 503.
     */
    @GetMapping("/health/dependencies")
    public ResponseEntity<Map<String, Object>> dependencies() {
        boolean redisUp = redisUp();
        boolean databaseUp = databaseUp();

        Map<String, Object> body = new LinkedHashMap<>();
        body.put("status", redisUp && databaseUp ? "UP" : "DEGRADED");
        body.put("redis", redisUp ? "UP" : "DOWN");
        body.put("database", databaseUp ? "UP" : "DOWN");

        HttpStatus status = redisUp && databaseUp ? HttpStatus.OK : HttpStatus.SERVICE_UNAVAILABLE;
        return ResponseEntity.status(status).body(body);
    }

    private boolean redisUp() {
        try {
            redisTemplate.opsForValue().get("health:probe");
            return true;
        } catch (RuntimeException e) {
            return false;
        }
    }

    private boolean databaseUp() {
        try (Connection connection = dataSource.getConnection()) {
            return connection.isValid(2);
        } catch (Exception e) {
            return false;
        }
    }
}
