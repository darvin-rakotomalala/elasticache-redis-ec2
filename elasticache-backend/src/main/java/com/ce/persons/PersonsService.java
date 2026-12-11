package com.ce.persons;

import com.ce.exception.PersonAlreadyExistsException;
import com.ce.exception.PersonNotFoundException;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.util.StringUtils;
import com.ce.cache.CacheResult;
import com.ce.cache.CacheService;

/**
 * CRUD service for {@link Persons}.
 *
 * <ul>
 *   <li><b>Read by id</b>: served from Redis; on a miss loaded from Aurora and cached with a 10 minute TTL.</li>
 *   <li><b>Create / Update</b>: written to the database, then the cache entry is refreshed (cache put).</li>
 *   <li><b>Delete</b>: removed from the database, then the cache entry is evicted.</li>
 *   <li><b>List</b>: always read from the database (never cache everything; avoids list invalidation).</li>
 * </ul>
 */
@Service
public class PersonsService {

    static final String KEY_PREFIX = "persons:";

    private final PersonsRepository repository;
    private final CacheService cache;

    public PersonsService(PersonsRepository repository, CacheService cache) {
        this.repository = repository;
        this.cache = cache;
    }

    public CacheResult<PersonResponse> get(Integer id) {
        return cache.getData(key(id), PersonResponse.class, () -> repository.findById(id)
                .map(PersonResponse::from)
                .orElseThrow(() -> new PersonNotFoundException(id)));
    }

    public Page<PersonResponse> list(String city, int page, int size) {
        Pageable pageable = PageRequest.of(page, size, Sort.by("personId"));
        Page<Persons> result = StringUtils.hasText(city)
                ? repository.findByCityIgnoreCase(city.trim(), pageable)
                : repository.findAll(pageable);
        return result.map(PersonResponse::from);
    }

    public PersonResponse create(PersonRequest request) {
        Integer id = request.personId();
        if (id != null) {
            if (repository.existsById(id)) {
                throw new PersonAlreadyExistsException(id);
            }
        } else {
            id = repository.nextId();
        }

        Persons saved;
        try {
            saved = repository.save(new Persons(id, request.fullName().trim(), normalize(request.city())));
        } catch (DataIntegrityViolationException e) {
            // Two concurrent creates picked the same id
            throw new PersonAlreadyExistsException(id);
        }

        PersonResponse response = PersonResponse.from(saved);
        cache.put(key(id), response);
        return response;
    }

    public PersonResponse update(Integer id, PersonRequest request) {
        Persons person = repository.findById(id).orElseThrow(() -> new PersonNotFoundException(id));
        person.setFullName(request.fullName().trim());
        person.setCity(normalize(request.city()));

        PersonResponse response = PersonResponse.from(repository.save(person));
        cache.put(key(id), response);   // @CachePut equivalent: cache is updated immediately
        return response;
    }

    public void delete(Integer id) {
        boolean existed = repository.existsById(id);
        if (existed) {
            repository.deleteById(id);
        }
        cache.evict(key(id));           // @CacheEvict equivalent (also clears any stale entry)
        if (!existed) {
            throw new PersonNotFoundException(id);
        }
    }

    static String key(Integer id) {
        return KEY_PREFIX + id;
    }

    private static String normalize(String value) {
        return StringUtils.hasText(value) ? value.trim() : null;
    }
}
