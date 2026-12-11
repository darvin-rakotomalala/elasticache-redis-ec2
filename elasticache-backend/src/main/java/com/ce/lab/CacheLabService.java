package com.ce.lab;

import java.time.Duration;
import java.util.Locale;

import org.springframework.stereotype.Service;
import org.springframework.util.StringUtils;
import com.ce.cache.CacheResult;
import com.ce.cache.CacheService;
import com.ce.config.AppProperties;
import com.ce.persons.PersonsRepository;

/**
 * Java version of the "Lab 2" Python script (script.py).
 *
 * <pre>
 * Python                                    Java
 * ----------------------------------------  ------------------------------------------------
 * fetch(sql): Cache.get(sql)                CacheService.getData(key, ...)  (redisTemplate GET)
 * sleep(10) before querying MySQL           app.lab.simulated-db-delay
 * record(sql)[0]                            PersonsRepository count query
 * Cache.set(sql, res); Cache.expire(sql,30) set(key, value, TTL)   TTL = app.lab.ttl (30s)
 * time.time() before/after                  timeTakenMs in the response
 * </pre>
 * <p>
 * Arbitrary SQL is deliberately NOT accepted over HTTP (SQL injection / data exfiltration risk);
 * the demo query is a fixed, parameterised count of rows in sattu_schema.Persons.
 */
@Service
public class CacheLabService {

    private final CacheService cache;
    private final PersonsRepository repository;
    private final AppProperties props;

    public CacheLabService(CacheService cache, PersonsRepository repository, AppProperties props) {
        this.cache = cache;
        this.repository = repository;
        this.props = props;
    }

    public LabResult personCount(String city) {
        String normalizedCity = StringUtils.hasText(city) ? city.trim().toLowerCase(Locale.ROOT) : null;
        String key = "lab:persons:count:" + (normalizedCity == null ? "all" : normalizedCity);
        Duration ttl = props.lab().ttl();

        long start = System.nanoTime();
        CacheResult<Long> result = cache.getData(key, Long.class, ttl, () -> {
            simulateDatabaseLatency();
            return normalizedCity == null ? repository.count() : repository.countByCityIgnoreCase(normalizedCity);
        });
        double elapsedMs = (System.nanoTime() - start) / 1_000_000.0;

        String message = result.isHit()
                ? "Data is available in Cache"
                : "Data is not available in Cache, queried the database";
        String query = normalizedCity == null
                ? "SELECT COUNT(*) FROM Persons"
                : "SELECT COUNT(*) FROM Persons WHERE lower(City) = '" + normalizedCity + "'";

        return new LabResult(query, result.value(), result.source().name(), message, elapsedMs, ttl.toSeconds());
    }

    private void simulateDatabaseLatency() {
        Duration delay = props.lab().simulatedDbDelay();
        if (delay.isZero() || delay.isNegative()) {
            return;
        }
        try {
            Thread.sleep(delay.toMillis());
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }
}
