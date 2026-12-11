package com.ce.util;

import tools.jackson.databind.DeserializationFeature;
import tools.jackson.databind.json.JsonMapper;

/**
 * Small JSON helper (Jackson 3, the default in Spring Boot 4) used to turn objects into the
 * String values stored in Redis and to parse the Aurora credentials secret.
 */
public final class JsonSupport {

    private static final JsonMapper MAPPER = JsonMapper.builder()
            .disable(DeserializationFeature.FAIL_ON_UNKNOWN_PROPERTIES)
            .build();

    private JsonSupport() {
    }

    public static String write(Object value) {
        try {
            return MAPPER.writeValueAsString(value);
        } catch (Exception e) {
            throw new IllegalArgumentException("Cannot serialize " + value.getClass().getSimpleName() + " to JSON", e);
        }
    }

    public static <T> T read(String json, Class<T> type) {
        try {
            return MAPPER.readValue(json, type);
        } catch (Exception e) {
            // Never put the payload in the message: it may be a secret.
            throw new IllegalArgumentException("Cannot parse JSON as " + type.getSimpleName(), e);
        }
    }
}
