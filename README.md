Ballerina Persist - SQL Library
===================

[![Build](https://github.com/ballerina-platform/module-ballerinax-persist.sql/actions/workflows/build-timestamped-master.yml/badge.svg)](https://github.com/ballerina-platform/module-ballerinax-persist.sql/actions/workflows/build-timestamped-master.yml)
[![codecov](https://codecov.io/gh/ballerina-platform/module-ballerinax-persist.sql/branch/main/graph/badge.svg)](https://codecov.io/gh/ballerina-platform/module-ballerinax-persist.sql)
[![Security Scan](https://github.com/ballerina-platform/module-ballerinax-persist.sql/actions/workflows/security-scan.yml/badge.svg)](https://github.com/ballerina-platform/module-ballerinax-persist.sql/actions/workflows/security-scan.yml)
[![GraalVM Check](https://github.com/ballerina-platform/module-ballerinax-persist.sql/actions/workflows/build-with-bal-test-graalvm.yml/badge.svg)](https://github.com/ballerina-platform/module-ballerinax-persist.sql/actions/workflows/build-with-bal-test-graalvm.yml)
[![GitHub Last Commit](https://img.shields.io/github/last-commit/ballerina-platform/module-ballerinax-persist.sql.svg)](https://github.com/ballerina-platform/module-ballerinax-persist.sql/commits/main)
[![GitHub Issues](https://img.shields.io/github/issues/ballerina-platform/ballerina-standard-library/module/persist.sql.svg?label=Open%20Issues)](https://github.com/ballerina-platform/ballerina-standard-library/labels/module%2Fpersist.sql)

## Overview

Ballerina Persist provides a powerful and type-safe way to interact with relational databases. It simplifies data persistence by providing a high-level API for performing CRUD operations and complex queries. The Persist SQL module enables seamless integration with various SQL databases, allowing you to manage your application's data with ease and efficiency.

### Key Features

- Type-safe data persistence with relational databases
- Simplified CRUD operations and complex query support
- Automatic mapping of data to Ballerina types
- Support for various SQL databases and dialects
- Efficient connection management and resource handling
- GraalVM compatible for native image builds

## Expose the tables as a REST or GraphQL API

To expose the tables of a database over HTTP or GraphQL without writing a service, generate a data service with `bal persist`. For an existing database, one command creates the model from its tables and enables the service, and `bal build` generates it:

```
$ bal persist pull --datastore mysql --host localhost --port 3306 --user root --database db --dataservice http
```

`--datastore` takes `mysql`, `mssql` or `postgresql`, and `--dataservice` takes `http` or `graphql`. `bal build` creates `Config.toml` with the database connection values; fill them in and start the service with `bal run`.

It serves each exposed table as it is: create, read, update and delete, with filters, sorting, paging and relations. `pull` names in a warning each table that it cannot expose, such as one with an unsupported column type. The service has no authentication unless it is enabled, with `auth = true` in the `[tool.persist.options.dataservice]` table of `Ballerina.toml`. Enable it, and expose only the tables and operations that callers need, before deploying the service.

For the command's options, see [`ballerina/tool.persist`](https://central.ballerina.io/ballerina/tool.persist/latest); for the paths and query parameters of the HTTP service and its authentication, [`ballerina/dataservice.http`](https://central.ballerina.io/ballerina/dataservice.http/latest); and for the GraphQL schema, [`ballerina/dataservice.graphql`](https://central.ballerina.io/ballerina/dataservice.graphql/latest).

## Use the generated client in a service

For custom logic, write a service that calls the generated client. For an existing database, `bal persist pull` creates the model from its tables. Each entity is a resource of the client, the calls take part in a Ballerina `transaction`, and `queryNativeSQL` and `executeNativeSQL` run SQL that the resources do not cover, such as an aggregate or a conditional update. For example, with the `Product` and `Order` entities of a MySQL database generated into the `db` module of the `shop` package:

```ballerina
import ballerina/http;
import ballerinax/persist.sql as psql;
import shop.db;

type InsufficientStock distinct error;

final db:Client dbClient = check new ();

service /orders on new http:Listener(9090) {

    resource function post .(db:OrderInsert request) returns http:Created|http:BadRequest|http:Conflict|error {
        if request.quantity <= 0 {
            return http:BAD_REQUEST;
        }
        transaction {
            // Decrements the stock only when it covers the order, so two orders cannot take the same stock.
            psql:ExecutionResult result = check dbClient->executeNativeSQL(`
                UPDATE Product SET stock = stock - ${request.quantity}
                WHERE id = ${request.productId} AND stock >= ${request.quantity}`);
            if result.affectedRowCount != 1 {
                fail error InsufficientStock("insufficient stock");
            }
            _ = check dbClient->/orders.post([request]);
            check commit;
        } on fail error e {
            return e is InsufficientStock ? http:CONFLICT : e;
        }
        return http:CREATED;
    }
}
```

The SQL of a native SQL method is the database's own, so it uses the table and column names of the database, which are those of `@sql:Name` where the model maps a name. MySQL takes the names as they are written here. PostgreSQL and H2 need each name quoted in the case the database has it, such as `"Product"` and `"stock"`, because the generated schema creates them quoted.

## How to use with `bal persist`

By default, `bal persist` utilizes the in-memory data store. Therefore, you must explicitly specify an SQL data store as follows:

### Integrate to `bal build`

1. Initialize `bal persist` and integrate to `bal build` using the following command,

    ```
    $ bal persist add --datastore [mysql/mssql/postgresql] --module <module_name>
    ```

2. After defining the entities, build the application using the following command,

    ```
    $ bal build
    ```

### One time generation

1. Initialize `bal persist` using the following command,

    ```
    $ bal persist init
    ```

2. Generate the persist client using the following command,

    ```
    $ bal persist generate --datastore [mysql/mssql/postgresql] --module <module_name>
   ```

## Supported Ballerina Types

### MySQL

The following table lists the Ballerina types supported by the MySQL data store and the corresponding SQL types used to store the data in the database.

|  Ballerina Type  |    SQL Type     |
|:----------------:|:---------------:|
|       int        |       INT       |
|      float       |     DOUBLE      |
|     decimal      | DECIMAL(65,30)  |
|      string      |  VARCHAR(191)   |
|     boolean      |     BOOLEAN     |
|      byte[]      |    LONGBLOB     |
|        ()        |      NULL       |
|    time:Date     |      DATE       |
|  time:TimeOfDay  |      TIME       |
|     time:Utc     |    TIMESTAMP    |
|    time:Civil    |    DATETIME     |
|       enum       |      ENUM       |

### MSSQL

The following table lists the Ballerina types supported by the MSSQL data store and the corresponding SQL types used to store the data in the database.

|  Ballerina type  |       SQL type       |
|:----------------:|:--------------------:|
|       int        |         INT          |
|      float       |        FLOAT         |
|     decimal      |    DECIMAL(38,30)    |
|      string      |     VARCHAR(191)     |
|     boolean      |         BIT          |
|      byte[]      |    VARBINARY(MAX)    |
|        ()        |         NULL         |
|    time:Date     |         DATE         |
|  time:TimeOfDay  |         TIME         |
|     time:Utc     |      DATETIME2       |
|    time:Civil    |      DATETIME2       |
|       enum       | VARCHAR with checks. |

### PostgreSQL

The following table lists the Ballerina types supported by the PostgreSQL data store and the corresponding SQL types used to store the data in the database.

|  Ballerina type  |       SQL type       |
|:----------------:|:--------------------:|
|       int        |         INT          |
|      float       |        FLOAT         |
|     decimal      |    DECIMAL(65,30)    |
|      string      |     VARCHAR(191)     |
|     boolean      |       BOOLEAN        |
|      byte[]      |        BYTEA         |
|        ()        |         NULL         |
|    time:Date     |         DATE         |
|  time:TimeOfDay  |         TIME         |
|     time:Utc     |      TIMESTAMP       |
|    time:Civil    |      TIMESTAMP       |
|       enum       | VARCHAR with checks. |

The default length for some SQL types can be changed using the [Advanced SQL type annotations](#type-mapping). If you want even more control over the SQL types, you can change the SQL types in the `script.sql` file generated by the `bal build` or the `persist generate` command before executing the script. It may not work for all the types.

## Advanced SQL annotations

To have a custom name and type mappings in the database implementation and to declare indexes, generated fields, and custom foreign keys, the below annotations can be used in the data model definition. Note that these annotations can only be used with SQL data stores.

In order to use them, you must first import the `persist.sql` package to your data model definition file as follows.

```ballerina
import ballerinax/persist.sql;
```

### Name mapping with `Name` annotation

- Map entity name to table name

```ballerina
@sql:Name {value: "people"}
type Person record {|
    readonly int id;
    string name;
    string address;
|};
```

The `Person` entity will be mapped to the `people` table in the database.

- Map field name to column name

```ballerina
type Person record {|
    @sql:Name {value: "person_id"}
    readonly int id;
    @sql:Name {value: "full_name"}
    string name;
    string address;
|};
```

The `id` field will be mapped to the `person_id` column in the database, and the `name` field will be mapped to the `full_name` column in the database.

### Type mapping

#### `Varchar` annotation

```ballerina
type Person record {|
    readonly int id;
    @sql:Varchar {length: 100}
    string name;
    string address;
|};
```

The `name` field will have a `VARCHAR(100)` column in the database. The `@sql:Varchar` annotation can only be used on `string` fields.

#### `Char` annotation

```ballerina
type Person record {|
    @sql:Char {length: 12}
    readonly string nic;
    string name;
    string address;
|};
```

The `nic` field will have a `CHAR(12)` column in the database. The `@sql:Char` annotation can only be used on `string` fields.

#### `Decimal` annotation

```ballerina
type Person record {|
    readonly int id;
    @sql:Decimal {precision: [10,2]}
    decimal salary;
    string address;
|};
```

The `salary` field will have a `DECIMAL(10,2)` column in the database. The `@sql:Decimal` annotation can only be used on `decimal` fields.

### Declare indexes

#### `Index` annotation

This annotation lets you define an index on a specific field. Optionally, you can provide an index name as a `string` or a set of index names as a `string[]` in situations where a single field takes part in multiple indexes. A composite index can be created by repeating the same index name in multiple fields. In this case, the order of index columns will be the order in which the respective fields are declared in the record type.

```ballerina
type Person record {|
    @sql:Index {name: "idx_name"}
    readonly int id;
    @sql:Index {name: ["idx_name", "idx_another"]}
    string name;
    @sql:Index
    string address;
|};
```

The index `idx_name` is a composite index consisting of `id` and `name` fields. `idx_another` is just another index on the `name` field. The `address` field also has the `@sql:Index` annotation without the `name` property. Here, the index name will be generated by `persist` in `idx_[FIELD_NAME]` format, in which case the index name for the `address` field will become `idx_address`.

#### `UniqueIndex` annotation

This annotation lets you define a unique index on a specific field, and the usage is similar to the `@sql:Index` annotation.

```ballerina
type Person record {|
    readonly int id;
    @sql:UniqueIndex {name: "idx_person"}
    string nic;
    @sql:UniqueIndex {name: ["idx_person", "idx_another"]}
    string name;
    @sql:UniqueIndex
    string address;
|};
```

The unique index `idx_person` is a composite unique index consisting of `nic` and `name` fields. `idx_another` is just another unique index on the `name` field. The `address` field also has the `@sql:UniqueIndex` annotation without the `name` property. Here, the index name will be generated by `persist` in the `unique_idx_[FIELD_NAME]` format, in which case the index name for the `address` field becomes `unique_idx_address`.

### Declare generated fields with `Generated` annotation

The `@sql:Generated` annotation is used to declare a field as a generated field. This annotation can only be used on `readonly int` fields. Currently, only the `AUTO_INCREMENT` or an equivalent generation strategy is supported.

```ballerina
type Person record {|
    @sql:Generated
    readonly int id;
    string name;
    string address;
|};
```

The `id` field will be auto-generated and the [`PersonInsert`](https://ballerina.io/learn/persist-client-api/#insert-types) type will not have the `id` field as it should be auto-generated by the database. Refer the below table to understand how the generation strategy is implemented in different data stores.

|  Data store  |  Implementation  |
|:------------:|:----------------:|
|   `MySQL`    | `AUTO_INCREMENT` |
|   `MSSQL`    | `IDENTITY(1,1)`  |
| `PostgreSQL` |     `SERIAL`     |

### Declare custom foreign keys with `Relation` annotation

The `@sql:Relation` annotation can be used to declare your own custom foreign key field. You must put the foreign key on the correct side of the relationship (owner) and the key field must exist on the record type, and must be of the same type as the primary key of the referred entity. This is particularly useful when a foreign key is also a part of the composite primary key.

```ballerina
type Car record {|
   readonly int id;
   string name;
   int userId;
   @sql:Relation {keys: ["userId"]}
   User owner;
|};

type User record {|
   readonly int id;
   string name;
   Car[] cars;
|};
```

The `keys` field accepts an array of foreign keys and the length of it must be the same as the number of primary keys the referred entity has. Here, the field `userId` is used as the foreign key for the relation `owner` and it has been declared so through the `@sql:Relation` annotation. When the `@sql:Relation` annotation is used in a relation field, the foreign key will not be generated by default.

## Configuration
You need to set values for the following basic configuration parameters in the `Config.toml` file in your project to use the MySQL data store.

| Parameter  |             Description              |
|:----------:|:------------------------------------:|
|    host    |    The hostname of the DB server.    |
|    port    |      The port of the DB server.      |
|    user    |    The username of the DB server.    |
|  password  |    The password of the DB server.    |
|  database  | The name of the database to be used. |

The following is a sample `Config.toml` file with the MySQL data store configuration. This will be generated by the `bal build` or `bal persist generate` command (depending on how you generate the client API).

```toml
[<packageName>.<moduleName>]
host = "localhost"
port = 3306
user = "root"
password = ""
database = ""
```

Additionally, you can set values for advanced configuration parameters in the `Config.toml` file in your project to use the data store. Please refer to the individual connection documentation for more information on these parameters.
- [MySQL Connector documentation](https://lib.ballerina.io/ballerinax/mysql/latest)
- [MSSQL Connector documentation](https://lib.ballerina.io/ballerinax/mssql/latest)
- [PostgreSQL Connector documentation](https://lib.ballerina.io/ballerinax/postgresql/latest)

## How to Setup

### Set up a MySQL/MSSQL/PostgreSQL server instance
Select one of the methods below to set up a DB server.

> Tip: Keep the connection and authentication details for connecting to the DB server including the hostname, port, username, and password noted down.

* Install a DB server on your machine locally by downloading and installing the server software for different platforms.
* Use a cross-platform web-server solution such as XAMPP or WampServer.
* Use Docker to create a DB server deployment.
* Use a cloud-based DB solution such as Google’s CloudSQL, Amazon’s RDS, or Microsoft’s Azure Database.

### Generate the client API

You can generate the client API through either of the ways outlined in the [How to use with `bal persist`](#how-to-use-with-bal-persist) section.

## Issues and projects

Issues and Projects tabs are disabled for this repository as this is part of the Ballerina standard library. To report bugs, request new features, start new discussions, view project boards, etc. please visit Ballerina standard library [parent repository](https://github.com/ballerina-platform/ballerina-standard-library).

This repository only contains the source code for the package.

## Building from the source

### Set up the prerequisites

1. Download and install Java SE Development Kit (JDK) version 21 (from one of the following locations).
    * [Oracle](https://www.oracle.com/java/technologies/downloads/)
    * [OpenJDK](https://adoptium.net/)

2. Download and install [Docker](https://www.docker.com/get-started)

3. Export your GitHub personal access token with the read package permissions as follows.

        export packageUser=<Username>
        export packagePAT=<Personal access token>

### Building the source

Execute the commands below to build from source.

1. To build the library:

        ./gradlew clean build

2. To run the integration tests:

        ./gradlew clean test

3. To build the package without the tests:

        ./gradlew clean build -x test

4. To run only specific tests:

        ./gradlew clean build -Pgroups=<Comma separated groups/test cases>

5. To disable some specific test groups:

        ./gradlew clean build -Pdisable-groups=<Comma separated groups/test cases>

6. To debug the tests:

        ./gradlew clean build -Pdebug=<port>
        ./gradlew clean test -Pdebug=<port>

7. To debug the package with Ballerina language:

        ./gradlew clean build -PbalJavaDebug=<port>
        ./gradlew clean test -PbalJavaDebug=<port>

8. Publish ZIP artifact to the local `.m2` repository:

        ./gradlew clean build publishToMavenLocal

9. Publish the generated artifacts to the local Ballerina central repository:

        ./gradlew clean build -PpublishToLocalCentral=true

10. Publish the generated artifacts to the Ballerina central repository:

        ./gradlew clean build -PpublishToCentral=true

## Contributing to Ballerina

As an open source project, Ballerina welcomes contributions from the community.

For more information, go to the [contribution guidelines](https://github.com/ballerina-platform/ballerina-lang/blob/master/CONTRIBUTING.md).

## Code of conduct

All contributors are encouraged to read the [Ballerina code of conduct](https://ballerina.io/code-of-conduct).

## Useful links

* For more information go to the [`persist.sql` library](https://lib.ballerina.io/ballerinax/persist.sql/latest).
* Chat live with us via our [Discord server](https://discord.gg/ballerinalang).
* Post all technical questions on Stack Overflow with the [#ballerina](https://stackoverflow.com/questions/tagged/ballerina) tag.
