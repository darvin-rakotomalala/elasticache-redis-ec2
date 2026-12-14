package com.ce.persons;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.Size;

/**
 * Request body for create/update.
 * <ul>
 *   <li><b>Create (POST)</b>: {@code personId} must be omitted; PostgreSQL generates it.
 *       Sending it returns 400.</li>
 *   <li><b>Update (PUT)</b>: {@code personId} is optional; if present it must match the id in the URL.</li>
 * </ul>
 */
public record PersonRequest(
        @Positive Integer personId,
        @NotBlank @Size(max = 255) String fullName,
        @Size(max = 255) String city) {
}
