package com.ce.persons;

/**
 * API representation of a person. This is also the JSON document stored in Redis.
 */
public record PersonResponse(Integer personId, String fullName, String city) {

    public static PersonResponse from(Persons person) {
        return new PersonResponse(person.getPersonId(), person.getFullName(), person.getCity());
    }
}
