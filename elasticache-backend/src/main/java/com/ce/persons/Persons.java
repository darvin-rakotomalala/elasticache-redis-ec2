package com.ce.persons;

import jakarta.persistence.*;

/**
 * Maps {@code public.Persons (PersonID int PK, FullName varchar(255), City varchar(255))}.
 * Unquoted identifiers in the DDL are folded to lower case by PostgreSQL, hence the lower-case names.
 */
@Entity
@Table(name = "persons")
public class Persons {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    @Column(name = "personid")
    private Integer personId;

    @Column(name = "fullname", length = 255)
    private String fullName;

    @Column(name = "city", length = 255)
    private String city;

    protected Persons() {
        // required by JPA
    }

    // constructor for new rows: no id, the DB assigns it
    public Persons(String fullName, String city) {
        this.fullName = fullName;
        this.city = city;
    }

    public Integer getPersonId() {
        return personId;
    }

    public String getFullName() {
        return fullName;
    }

    public void setFullName(String fullName) {
        this.fullName = fullName;
    }

    public String getCity() {
        return city;
    }

    public void setCity(String city) {
        this.city = city;
    }
}
