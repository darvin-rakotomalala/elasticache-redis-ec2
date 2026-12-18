# Integrate Spring Boot application with Spring Cloud, Redis, and AWS ElastiCache Redis

A **Spring Boot 4 (Java 21)** CRUD REST API for `sattu_schema.Persons`, with **cache-aside** caching in **Amazon
ElastiCache for Redis** and persistence in **Aurora PostgreSQL**. It is built to run on the infrastructure in
the Terraform plan (EC2 + ALB + ElastiCache + Aurora).

```
GET /persons/{id}  ->  Redis (hit? return)  ->  miss: Aurora  ->  store in Redis (TTL 10 min)  ->  return
```

---

## 📖 Introduction

In cloud-native applications, distributed caching is a key mechanism for performance and scalability, especially in
microservice systems where managing service data can be difficult. As applications grow, databases become one of the
biggest performance bottlenecks.

Every user request that directly hits the database increases:

* ⏳ Response time
* 🔥 CPU utilization
* 🔌 Database connections
* 💸 Infrastructure cost

Instead of querying the database repeatedly, applications store frequently accessed data in memory. **Amazon ElastiCache
for Redis** is AWS's fully managed in-memory caching service, providing extremely fast data access
with microsecond latency.

---

## 🎯 Project Objectives

| # | Objective                                                                | Success measure                                                                       |
|---|--------------------------------------------------------------------------|---------------------------------------------------------------------------------------|
| 1 | 🧩 Provide a CRUD REST API for `Persons`, persisted in Aurora PostgreSQL | Create, read, list, update and delete work through the ALB                            |
| 2 | ⚡ Serve repeated reads from Redis using the cache-aside pattern         | First read returns `X-Cache: MISS`, the next returns `X-Cache: HIT`                   |
| 3 | 🔄 Keep the cache consistent and never depend on it                      | Updates refresh the entry, deletes evict it, and requests still work if Redis is down |
| 4 | 📈 Scale and stay available on Amazon ElastiCache                        | Cluster mode partitions data across shards, with replicas for failover                |

---

## 🏰 Architecture

### 🌐 High-Level Architecture

<img src="High-Level Architecture.png" alt="High-Level Architecture" width="500">

### 🏭 Production Architecture

<img src="Production Architecture.png" alt="Production Architecture" width="500">

---

## 🏁 Getting Started

### 📋 Prerequisites

* ☕ Java 21
* 🍃 Spring Boot 4 and Spring Data JPA
* 🧰 AWS SDK and Spring Cloud AWS
* 📦 Maven 3.6+
* 🐘 PostgreSQL
* 🔑 An AWS account with resource access, and the AWS CLI

### 🧱 Dependencies

* Spring Web
* Spring Data Redis
* Spring Cache
* Spring Boot Actuator

### 🔧 Run the application

```bash
mvn spring-boot:run
```

The application needs network access to Redis and Aurora, which are in private subnets.

---

## 🧩 Objective 1: CRUD REST API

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

Errors are returned as RFC 9457 problem JSON (400 validation, 404 not found, 409 conflict).

### 🧪 Test the API

```bash
# health check
curl -i http://<alb-dns>/health

# list: first 5 of the 100 seeded rows
curl -i "http://<alb-dns>/persons?size=5"

# create: id is generated; expect 201, personId 101, and a Location header
curl -i -X POST http://<alb-dns>/persons \
  -H "Content-Type: application/json" \
  -d '{"fullName":"Test User","city":"Quebec"}'

# read twice: first X-Cache: MISS, then X-Cache: HIT (if create cached it, the first may already be HIT)
curl -i http://<alb-dns>/persons/101
```

<img src="Get Persons.png" alt="Get Persons" width="700">

---

## ⚡ Objective 2: Cache-Aside with Redis

Cache-aside is the most commonly used caching strategy: the application manages both the cache and the database.

<img src="Cache Aside Pattern.png" alt="Cache Aside Pattern" width="550">

1. 🔎 Check Redis (`redisTemplate.opsForValue().get(key)`) and return on a **hit**
2. 💾 On a **miss**, call the database loader
3. 📥 Store the result with `redisTemplate.opsForValue().set(key, json, ttl)`, **TTL = 10 minutes** (`app.cache.ttl`)
4. 📤 Return the response

| ✅ Cache hit                            | ❌ Cache miss                                         |
|-----------------------------------------|-------------------------------------------------------|
| Request → Redis → data found → response | Request → Redis → no data → Aurora → Redis → response |
| Very fast                               | Slower once, then cached                              |

---

## 🔄 Objective 3: Cache Consistency and Resilience

`PersonsService` handles the rest of the CRUD lifecycle:

| Operation | Database | Cache             |
|-----------|----------|-------------------|
| Create    | Insert   | Refresh the entry |
| Update    | Update   | Refresh the entry |
| Delete    | Delete   | Evict the entry   |

🛟 If Redis is unreachable, the request is served from the database. The cache is best-effort, never a hard dependency.

💡 **Spring Cache equivalents:** the same behaviour can be expressed declaratively with annotations.

```java
@CachePut("persons")    // updates the cached entry
@CacheEvict("persons")  // removes the cached entry, useful after delete
```

---

## 📈 Objective 4: Scaling and Availability

Amazon ElastiCache is a fully managed service compatible with Valkey, Memcached and Redis OSS. A distributed cache lets
several application instances share the same cached data, which reduces repeated database queries.

* 🧱 **Cluster mode:** data is partitioned across shards for higher throughput.
* 🔁 **Replicas:** each shard can fail over to a replica.
* ↔️ **Scaling:** add shards or replicas, or change the node type. Node-based clusters can also use auto scaling, which
  has to be configured.

| Component              | Description              |
|:-----------------------|:-------------------------|
| 🏰 **Cluster**         | The Redis deployment     |
| 🖥️ **Node**            | A Redis server           |
| ✍️ **Primary**         | Handles reads and writes |
| 👓 **Replica**         | Read only                |
| 🔗 **Endpoint**        | Connection address       |
| ⚙️ **Parameter Group** | Redis settings           |

### 🌟 Impact of caching

1. ⚡ **Faster responses:** cached query results are returned without a database round trip.
2. 📉 **Lower database load:** frequently requested data no longer hits the database on every request.
3. 🛠️ **Less operational work:** ElastiCache manages the Redis nodes, patching and failover.

---

## 📚 Caching Concepts

### 🤔 Why caching?

| 🐢 Without caching                                      | 🚀 With Redis                                             |
|---------------------------------------------------------|-----------------------------------------------------------|
| User → Spring Boot → Database → Response                | User → Spring Boot → Redis → Database (only on a miss)    |
| High latency, database overload, slow APIs, higher cost | Faster responses, lower database load, better scalability |

### 🧠 Redis characteristics

In-memory key-value store · very fast · TTL · Pub/Sub · Streams · transactions · optional persistence

### 💼 Real-time use cases

User sessions · product catalog · OTP storage · shopping carts · API response cache · leaderboards · authentication
tokens · frequently accessed data

### 🗂️ Other caching strategies

| Strategy             | How it works                                                                                 |
|----------------------|----------------------------------------------------------------------------------------------|
| 📖 **Read-through**  | The application asks the cache, which loads from the database itself                         |
| ✏️ **Write-through** | Writes go to the cache and then synchronously to the database, keeping both in step          |
| 🕓 **Write-behind**  | Writes go to the cache and reach the database later in the background, improving write speed |

### ⏰ TTL (Time To Live)

A TTL sets how long an entry stays in the cache. When it expires, Redis removes the entry automatically.

### 🧹 Cache eviction

When memory is full, Redis removes entries according to its eviction policy, such as **LRU** (Least Recently Used),
**LFU** (Least Frequently Used) or **random**. LRU is a common choice.

---

## ✅ Best Practices

* 🎯 Cache frequently accessed data, not everything
* ⏰ Set TTLs to limit stale data
* 🔄 Invalidate or refresh entries when data changes
* 🧹 Choose an eviction policy suited to the workload
* 📦 Avoid very large objects
* 🧰 Use the Spring Cache abstraction, and `RedisTemplate` for advanced operations
* 🔐 Keep Redis private and enable encryption
* 🔁 Use replication for high availability
* 📊 Monitor the hit ratio and set CloudWatch alarms

---

## 🔭 Next Steps

* 🔒 The API has no authentication: add Spring Security before exposing it publicly.
* 🔑 Rotation of the Aurora password requires an application restart, because pool credentials are read once at startup.
* 🛡️ `sslmode=require` encrypts but does not verify the server certificate: use `verify-full` with the RDS CA bundle.
* 📚 Reads could use the Aurora reader endpoint (`/dev/elasticache-redis/db/reader-endpoint`, already allowed by IAM).

---

## 📝 Summary

Amazon ElastiCache for Redis is a valuable performance service for Spring Boot applications. Used well, it reduces
database load, lowers response times and improves scalability.

This project combines Spring Boot, Redis and Aurora PostgreSQL so that repeated reads come from memory while the
database remains the system of record. AWS manages the cache infrastructure, so you can focus on building features.
