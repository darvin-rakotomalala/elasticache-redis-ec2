package com.ce.persons;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

public interface PersonsRepository extends JpaRepository<Persons, Integer> {

    Page<Persons> findByCityIgnoreCase(String city, Pageable pageable);

    long countByCityIgnoreCase(String city);

    /**
     * Next free id (the table has a plain int primary key, ids start at 0).
     */
    @Query("select coalesce(max(p.personId), -1) + 1 from persons p")
    Integer nextId();
}
