package com.ce.lab;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import jakarta.validation.constraints.Size;

@RestController
@RequestMapping("/lab")
public class CacheLabController {

    private final CacheLabService service;

    public CacheLabController(CacheLabService service) {
        this.service = service;
    }

    /**
     * GET /lab/persons/count            -> total rows
     * GET /lab/persons/count?city=Detroit
     * Call it twice within the TTL: the first call is served by the database, the second by Redis.
     */
    @GetMapping("/persons/count")
    public LabResult count(@RequestParam(required = false) @Size(max = 100) String city) {
        return service.personCount(city);
    }
}
