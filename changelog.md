# Changelog
This file contains all the notable changes done to the Ballerina Persist SQL package through the releases.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- [Support the target types that `ballerina/dataservice` builds for a read that names its fields in the `get` methods of SQL clients](https://github.com/ballerina-platform/ballerina-library/issues/9948)

## [1.8.0] - 2026-05-11

### Added

- [Support skipping rows with `offsetClause` in SQL client queries, including `limit` on MSSQL](https://github.com/ballerina-platform/ballerina-library/issues/5846)

### Fixed

- [Return `persist:AlreadyExistsError` when an update violates a unique constraint](https://github.com/ballerina-platform/ballerina-library/issues/9391)
- [Return `persist:ConstraintViolationError` for foreign key violations on insert and delete](https://github.com/ballerina-platform/ballerina-library/issues/9359).
- [Fix invalid SQL built from a `limitClause` with an interpolation](https://github.com/ballerina-platform/ballerina-library/issues/9386)

## [1.7.4] - 2026-04-27

### Fixed

- [Fix MANY_TO_ONE secondary SELECT not aliasing SQL column names to Ballerina field names when `refColumn` differs from `refField`](https://github.com/ballerina-platform/ballerina-library/issues/8764).

## [1.7.3] - 2026-03-26

Documentation and metadata updates only (README, keywords). No API or behaviour changes.

## [1.7.2] - 2026-02-24

### Fixed

- [Fix array (MANY_TO_ONE) relations not populated in queryAsList](https://github.com/ballerina-platform/module-ballerinax-persist.sql/pull/117)

## [1.7.1] - 2026-02-12

### Fixed

- [Fix invalid arguments for the new query as list API](https://github.com/ballerina-platform/ballerina-library/issues/8601)

## [1.7.0] - 2025-12-12

### Added

- [Add support for querying multiple records as a list in SQL processors](https://github.com/ballerina-platform/ballerina-library/issues/8488)

## [1.5.0] - 2025-02-10

### Added
- [Added schema support for bal persist sql modules](https://github.com/ballerina-platform/ballerina-library/issues/7517)

## [1.4.1] - 2024-10-31

### Fixed
- [[Bug] Bal Persist fails when tries to retrieve record with a nonexistent associations](https://github.com/ballerina-platform/ballerina-library/issues/7304)

## [1.4.0] - 2024-08-20

### Added
- [Added support for H2 DB as a datasource](https://github.com/ballerina-platform/ballerina-library/issues/5715)

## [1.3.0] - 2024-05-03

### Added
- [Added support for PostgreSQL as a datasource](https://github.com/ballerina-platform/ballerina-library/issues/5829)
- [Added support for advanced SQL annotations](https://github.com/ballerina-platform/ballerina-library/issues/6013)
- [Added compiler plugin validations for new advanced SQL database annotations](https://github.com/ballerina-platform/ballerina-library/issues/6068)

### Changed
- [Fix class cast exception when executing query with non-global variable](https://github.com/ballerina-platform/persist-tools/issues/311)
- [Updated update query and delete query to support alias table names](https://github.com/ballerina-platform/ballerina-library/issues/6013)
- [Fix the bulk insert failure in sql modules](https://github.com/ballerina-platform/ballerina-library/issues/6563)

## [1.2.0] - 2023-09-18

### Added
- [Added support for executing native queries](https://github.com/ballerina-platform/ballerina-standard-library/issues/4546)

## [1.1.0] - 2023-06-30

### Added
- [Added support for MSSQL as a datasource](https://github.com/ballerina-platform/ballerina-standard-library/issues/4506)

### Changed
- [Updated error messages to be consistent across all data sources](https://github.com/ballerina-platform/ballerina-standard-library/issues/4360)
- [Escaped table and column names when executing queries](https://github.com/ballerina-platform/ballerina-standard-library/issues/4571)

## [1.0.0] - 2023-06-01

### Added
- [Initial release](https://github.com/ballerina-platform/ballerina-standard-library/issues/4488)
