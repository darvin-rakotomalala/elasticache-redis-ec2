package com.ce.persons;

import java.net.URI;
import java.util.List;

import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.data.domain.Page;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.web.servlet.support.ServletUriComponentsBuilder;
import com.ce.cache.CacheResult;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Size;

@RestController
@RequestMapping("/persons")
public class PersonsController {

    /**
     * Response header telling whether a GET was answered from Redis (HIT) or Aurora (MISS).
     */
    static final String CACHE_HEADER = "X-Cache";

    private final PersonsService service;

    public PersonsController(PersonsService service) {
        this.service = service;
    }

    /**
     * Create Person: POST /persons
     */
    @PostMapping
    public ResponseEntity<PersonResponse> create(@Valid @RequestBody PersonRequest request) {
        PersonResponse created = service.create(request);
        URI location = ServletUriComponentsBuilder.fromCurrentRequest()
                .path("/{id}")
                .buildAndExpand(created.personId())
                .toUri();
        return ResponseEntity.created(location).body(created);
    }

    /**
     * Get Person: GET /persons/{id}  (Redis first, database on a miss)
     */
    @GetMapping("/{id}")
    public ResponseEntity<PersonResponse> get(@PathVariable Integer id) {
        CacheResult<PersonResponse> result = service.get(id);
        return ResponseEntity.ok()
                .header(CACHE_HEADER, result.isHit() ? "HIT" : "MISS")
                .body(result.value());
    }

    /**
     * List Persons: GET /persons?city=Detroit&page=0&size=20 (straight from the database)
     */
    @GetMapping
    public ResponseEntity<List<PersonResponse>> list(
            @RequestParam(required = false) @Size(max = 255) String city,
            @RequestParam(defaultValue = "0") @Min(0) int page,
            @RequestParam(defaultValue = "20") @Min(1) @Max(100) int size) {
        Page<PersonResponse> result = service.list(city, page, size);
        return ResponseEntity.ok()
                .header("X-Total-Count", String.valueOf(result.getTotalElements()))
                .header(HttpHeaders.CACHE_CONTROL, "no-store")
                .body(result.getContent());
    }

    /**
     * Update Person: PUT /persons/{id}
     */
    @PutMapping("/{id}")
    public PersonResponse update(@PathVariable Integer id, @Valid @RequestBody PersonRequest request) {
        if (request.personId() != null && !request.personId().equals(id)) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                    "personId in the body must match the id in the URL");
        }
        return service.update(id, request);
    }

    /**
     * Delete Person: DELETE /persons/{id}
     */
    @DeleteMapping("/{id}")
    public ResponseEntity<Void> delete(@PathVariable Integer id) {
        service.delete(id);
        return ResponseEntity.noContent().build();
    }
}
