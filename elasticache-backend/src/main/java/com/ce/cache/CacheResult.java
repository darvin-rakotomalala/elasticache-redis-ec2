package com.ce.cache;

/**
 * A value together with where it came from (Redis cache hit vs. database after a miss).
 */
public record CacheResult<T>(T value, CacheSource source) {

    public boolean isHit() {
        return source == CacheSource.CACHE;
    }
}
