package com.ce.config;

/**
 * Resolved database connection settings. The password is never printed.
 */
public record DatabaseSettings(String jdbcUrl, String username, String password) {

    @Override
    public String toString() {
        return "DatabaseSettings[jdbcUrl=" + jdbcUrl + ", username=" + username + ", password=****]";
    }
}
