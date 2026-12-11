package com.ce.exception;

public class PersonAlreadyExistsException extends RuntimeException {

    public PersonAlreadyExistsException(Integer id) {
        super("Person with id " + id + " already exists");
    }
}
