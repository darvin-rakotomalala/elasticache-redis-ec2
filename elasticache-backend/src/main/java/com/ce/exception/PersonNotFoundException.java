package com.ce.exception;

public class PersonNotFoundException extends RuntimeException {

    public PersonNotFoundException(Integer id) {
        super("Person with id " + id + " was not found");
    }
}
