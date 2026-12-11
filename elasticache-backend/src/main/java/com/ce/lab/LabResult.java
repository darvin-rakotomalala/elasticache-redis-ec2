package com.ce.lab;

/**
 * Mirrors what the Python lab printed: the result, where it came from, and the time taken.
 */
public record LabResult(String query, Long result, String source, String message, double timeTakenMs, long ttlSeconds) {
}
