## Integrate Spring Boot application with Spring Cloud, Redis, and AWS ElastiCache Redis

Spring Boot 4 (Java 21) CRUD REST API for `sattu_schema.Persons` with **cache-aside** caching in **Amazon ElastiCache
for Redis** and persistence in **Aurora PostgreSQL**. Built to run on the infrastructure in your Terraform plan (EC2 +
ALB + ElastiCache + Aurora).

```
GET /persons/{id}  ->  Redis (hit? return)  ->  miss: Aurora  ->  store in Redis (TTL 10 min)  ->  return
```

### Introduction

In cloud-native applications today, distributed caching is a key mechanism that enhances performance and scalability.
Such architectures are prevalent in systems built on microservices, where service data management can be an uphill task.
As applications grow, databases become one of the biggest performance bottlenecks.

Every user request that directly hits the database increases:

* Response time
* CPU utilization
* Database connections
* Infrastructure cost

Instead of querying the database repeatedly, applications store frequently accessed data in memory.

**Amazon ElastiCache for Redis** is AWS's fully managed in-memory caching service that provides extremely fast data
access with microsecond latency.

In this project, we will integrate Spring Boot with Amazon ElastiCache Redis and implement enterprise caching using
Spring Cache.

### Why Distributed Caching?

Amazon ElastiCache is a fully managed, Valkey-, Memcached-, and Redis OSS-compatible service that delivers real-time,
cost-optimized performance for modern applications with 99.99% SLA availability. ElastiCache speeds up application
performance, scaling to millions of operations per second with microsecond response time.

A distributed cache allows simultaneous access for several microservices or instances of an application. It cuts out on
the need for sending the same request for data to the underlying database or source repeatedly, thus increasing response
times and putting more load on the system. For instance, results of frequently queried data like user profiles or
product details can massively decrease latency and reduce pressure on the database.

With the growing traffic, the frequency of database queries started to increase, which slowed the application. The
solution? A distributed cache built upon Spring Cloud, which leverages Redis and AWS ElastiCache.

### Why Caching?

Without caching:

```
User Request
↓
Spring Boot
↓
Database
↓
Response

```

Every request goes to the database.

Problems:

* High latency
* Database overload
* Slow APIs
* Higher infrastructure cost

### With Redis Cache

```
User Request
↓
Spring Boot
↓
Redis Cache
↓
Database (Only if Cache Miss)

```

Benefits:

* Faster response
* Lower database load
* Better scalability
* Improved user experience

### What is Amazon ElastiCache?

Amazon ElastiCache is a fully managed in-memory caching service.

Supported engines:

* Redis
* Memcached

Redis is the most popular option for Spring Boot applications.

### Redis Characteristics

* In-memory database
* Key-Value store
* Extremely fast
* Supports TTL
* Supports Pub/Sub
* Supports Streams
* Supports Transactions
* Supports Persistence

### Leveraging AWS ElastiCache for Scaling

By using AWS Elasticache, we were able to scale the cache dynamically. ElastiCache handles horizontal scaling and
ensures that Redis can handle high throughput as the traffic increases. With cluster mode enabled, Redis automatically
partitions the data across multiple nodes, providing better fault tolerance and throughput.

### High-Level Architecture

      ARCHITECTURE

### Production Architecture

      ARCHITECTURE

### Real-Time Use Cases

Redis is commonly used for:

* User Sessions
* Product Catalog
* OTP Storage
* Shopping Cart
* API Response Cache
* Leaderboards
* Authentication Tokens
* Frequently Accessed Data

### Cache Aside Pattern

Most commonly used caching strategy.

      ARCHITECTURE

Flow:

* Check Redis
* Cache Hit → Return
* Cache Miss → Query Database
* Store in Redis
* Return Response

### Cache Hit

```
Request
↓
Redis
↓
Data Found
↓
Return Response
```

Very fast.

### Cache Miss

```
Request
↓
Redis
↓
No Data
↓
Database
↓
Redis
↓
Response
```

### Read Through Cache

* Application requests data.
* Cache automatically loads data from database.
* Useful in managed caching systems.

### Write Through Cache

```
Application
↓
Redis
↓
Database
```

Both cache and database stay synchronized.

### Write Behind Cache

```
Application
↓
Redis
↓
Background Sync
↓
Database
```

Improves write performance.

### Cache TTL

TTL
Time To Live
Example:

```
User Profile
↓
Cache
↓
30 Minutes

```

After expiration:

Redis removes the entry automatically.

### Cache Eviction

Redis removes old data when memory is full.

Policies include:

* LRU
* LFU
* FIFO
* Random

Most applications use:

LRU

Least Recently Used.

### ElastiCache Components

         TAB

### Real-World Impact

Here’s a look at the improvements we saw after implementing Redis for caching:

1. **Improved Response Times**: By caching the results of database queries (e.g., user data, product details), we
   reduced the load on the database and improved response times, making the application more responsive.
2. **Reduced Database Load**: Frequently queried data no longer hit the database on every request, freeing up database
   resources for more critical tasks.
3. **Automatic Scaling with Elasticache**: AWS Elasticache made it easy to scale the Redis cache based on demand. We
   didn’t need to manually manage Redis clusters, and AWS automatically scaled the infrastructure as traffic increased.

### Pre-requisites

***

* Java 21
* Spring Boot 4
* Spring Data JPA
* AWS SDK and AWS Spring Cloud
* Maven 3+
* PostgreSQL
* AWS account with resource access
* AWS CLI

**Dependencies**

* Spring Web
* Spring Data Redis
* Cache
* Actuator

### Architecture overview

***

<img src="Spring_Boot_ElastiCache.png" alt="Spring Boot Architecture" width="350">

### Run & Test REST API

***

* Run application `mvn spring-boot:run`

| Method | Path                            | Description                                              |
|--------|---------------------------------|----------------------------------------------------------|
| GET    | `/health`                       | ALB health check (shallow, always 200)                   |
| GET    | `/health/dependencies`          | Redis + Aurora check (200 / 503)                         |
| POST   | `/persons`                      | Create. `personId` optional (next free id is used)       |
| GET    | `/persons/{id}`                 | Read via cache. Header `X-Cache: HIT` or `MISS`          |
| GET    | `/persons?city=&page=0&size=20` | List straight from the database (`X-Total-Count` header) |
| PUT    | `/persons/{id}`                 | Update (database + cache refresh)                        |
| DELETE | `/persons/{id}`                 | Delete (database + cache evict)                          |
| GET    | `/lab/persons/count?city=`      | Java version of the Python "Lab 2" timing demo           |

Errors are RFC 9457 problem JSON (400 validation, 404 not found, 409 conflict).

* Health Check: ```GET http://<alb-dns>/health```
* Create Persons: ```POST http://<alb-dns>/persons```
* Get Persons: ```GET http://<alb-dns>/persons/{id}```

```
# list: should return the 100 seeded rows' first page
curl -i "http://<alb-dns>/persons?size=5"

# create: id is generated; expect 201, personId 101, and a Location header
curl -i -X POST http://<alb-dns>/persons \
  -H "Content-Type: application/json" \
  -d '{"fullName":"Test User","city":"Quebec"}'

# create with an id: expect 400
curl -i -X POST http://<alb-dns>/persons \
  -H "Content-Type: application/json" \
  -d '{"personId":5,"fullName":"Nope"}'

# read twice: first X-Cache: MISS, then X-Cache: HIT (if create cached it, the first may already be HIT)
curl -i http://<alb-dns>/persons/101
```

1. checks Redis (`redisTemplate.opsForValue().get(key)`), returns on a **hit**
2. on a **miss** calls the database loader
3. stores the result with `redisTemplate.opsForValue().set(key, json, ttl)`, **TTL = 10 minutes** (`app.cache.ttl`)

```
First request
↓
Database
↓
Redis

Second request
↓
Redis
```

`PersonsService` adds the rest of the CRUD lifecycle: create/update refresh the cached entry, delete evicts it.
If Redis is unreachable the request is served from the database (cache is best-effort, never a hard dependency).

* Update Persons: ```PUT http://alb-dns/persons/{id}```

```
// Cache Put - Updates cache immediately.
@CachePut("persons")
```

* Delete Persons: ```DELETE http://alb-dns/persons/{id}```

```
// Cache Evict
@CacheEvict("persons")

// Removes cached object.
// Useful after delete.
```

Flow

      ARCHITECTURE

## Best Practices

* Cache frequently accessed data
* Never cache everything
* Use TTL
* Evict stale cache
* Monitor hit ratio
* Keep Redis private
* Enable encryption
* Use Spring Cache abstraction
* Use RedisTemplate for advanced operations
* Use replication for HA
* Avoid very large objects
* Use CloudWatch alarms

### Best Practices for Distributed Caching

To ensure that our caching strategy was effective and efficient, we followed several best practices:

1. **Set Appropriate TTL (Time-to-Live)**: We configured a TTL for all cached data to prevent serving stale data. For
   example, cached user profiles were set to expire after 15 minutes to ensure that updated information was reflected in
   the cache.
2. Eviction Policy: We configured Redis with the **LRU (Least Recently Used)** eviction policy to ensure that when the
   cache was full, the least frequently accessed data was evicted first, preventing memory bloat.
3. **Consistency Between Cache and Database**: We used a **cache-aside** strategy where our application was responsible
   for reading and writing data to both the cache and the database. We also implemented cache invalidation logic to keep
   the cache consistent with the database when data was updated.
4. **Use Redis Clustering for High Availability**: Redis’ clustering capabilities ensured that our cache could handle
   more data and traffic without performance degradation. Elasticache handled the complexity of managing clusters, which
   allowed us to focus on business logic.

## Summary

***

Amazon ElastiCache Redis is one of the most valuable performance optimization services for enterprise Spring Boot
applications. When used correctly, it can dramatically reduce database load, lower response times, and improve
scalability.

By implementing distributed caching with Spring Cloud, Redis, and AWS ElastiCache, we were able to significantly improve
our application’s performance and scalability. The solution helped reduce database load, improve response times, and
scale automatically as the application grew.

If you are building microservices on the cloud and want to improve your application's performance, Redis is an excellent
solution for caching. It integrates seamlessly with Spring, and by using AWS Elasticache, you can offload infrastructure
management while focusing on building great features.

## Notes / next steps

* No authentication on the API: add Spring Security before exposing it publicly.
* Secrets Manager rotation of the Aurora password requires an app restart (pool credentials are read once at startup).
* `sslmode=require` encrypts but does not verify the server certificate; use `verify-full` with the RDS CA bundle to
  harden.
* Reads could use the Aurora reader endpoint (`/dev/elasticache-redis/db/reader-endpoint`, already allowed by IAM).
