package com.ce.persons;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.PositiveOrZero;
import jakarta.validation.constraints.Size;

/**
 * Request body for create/update. {@code personId} is optional on create (the next free id is
 * used when omitted) and, if present on update, must match the id in the URL.
 */
public record PersonRequest(
        @PositiveOrZero Integer personId,
        @NotBlank @Size(max = 255) String fullName,
        @Size(max = 255) String city) {
}
