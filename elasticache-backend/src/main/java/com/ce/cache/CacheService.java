package com.ce.cache;

import java.time.Duration;
import java.util.function.Supplier;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.redis.core.RedisTemplate;
import org.springframework.stereotype.Service;
import com.ce.config.AppProperties;
import com.ce.util.JsonSupport;

/**
 * Cache-aside access to Amazon ElastiCache (Redis).
 *
 * <p>{@link #getData} implements the caching rule:
 * <ol>
 *   <li>check whether the data is in the Redis cache; if so, return it (cache hit)</li>
 *   <li>otherwise (cache miss) load it from the database</li>
 *   <li>store it in Redis with a TTL (default 10 minutes) using {@code redisTemplate}, and return it</li>
 * </ol>
 *
 * <p>Redis is treated as an optimisation, not a dependency: if it is unreachable or holds an
 * unreadable value, the request is served from the database instead of failing.
 */
@Service
public class CacheService {

    private static final Logger log = LoggerFactory.getLogger(CacheService.class);

    private final RedisTemplate<String, String> redisTemplate;
    private final Duration defaultTtl;

    public CacheService(RedisTemplate<String, String> redisTemplate, AppProperties props) {
        this.redisTemplate = redisTemplate;
        this.defaultTtl = props.cache().ttl();
    }

    /**
     * Cache-aside read using the default TTL (10 minutes).
     */
    public <T> CacheResult<T> getData(String key, Class<T> type, Supplier<T> dbLoader) {
        return getData(key, type, defaultTtl, dbLoader);
    }

    /**
     * Cache-aside read with an explicit TTL.
     */
    public <T> CacheResult<T> getData(String key, Class<T> type, Duration ttl, Supplier<T> dbLoader) {
        // 1. Check if data is in cache
        T cached = readFromCache(key, type);
        if (cached != null) {
            log.debug("Cache HIT  key={}", key);
            return new CacheResult<>(cached, CacheSource.CACHE);
        }

        // 2. Cache miss: fetch data from database
        log.debug("Cache MISS key={}", key);
        T fromDb = dbLoader.get();

        // 3. Store in cache for future requests (TTL)
        if (fromDb != null) {
            put(key, fromDb, ttl);
        }
        return new CacheResult<>(fromDb, CacheSource.DATABASE);
    }

    /**
     * Write (or overwrite) an entry with the default TTL.
     */
    public void put(String key, Object value) {
        put(key, value, defaultTtl);
    }

    /**
     * Write (or overwrite) an entry with an explicit TTL. Failures are logged, never thrown.
     */
    public void put(String key, Object value, Duration ttl) {
        try {
            redisTemplate.opsForValue().set(key, JsonSupport.write(value), ttl);
        } catch (RuntimeException e) {
            log.warn("Could not write key {} to Redis ({}); continuing without cache", key, e.toString());
        }
    }

    /**
     * Remove an entry. Failures are logged, never thrown.
     */
    public void evict(String key) {
        try {
            redisTemplate.delete(key);
        } catch (RuntimeException e) {
            log.warn("Could not evict key {} from Redis ({})", key, e.toString());
        }
    }

    private <T> T readFromCache(String key, Class<T> type) {
        String json;
        try {
            json = redisTemplate.opsForValue().get(key);
        } catch (RuntimeException e) {
            log.warn("Redis unavailable while reading key {} ({}); falling back to database", key, e.toString());
            return null;
        }
        if (json == null) {
            return null;
        }
        try {
            return JsonSupport.read(json, type);
        } catch (IllegalArgumentException e) {
            log.warn("Discarding unreadable cache entry for key {}", key);
            evict(key);
            return null;
        }
    }
}
