// Copyright (c) 2023 WSO2 LLC. (http://www.wso2.org) All Rights Reserved.
//
// WSO2 LLC. licenses this file to you under the Apache License,
// Version 2.0 (the "License"); you may not use this file except
// in compliance with the License.
// You may obtain a copy of the License at
//
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing,
// software distributed under the License is distributed on an
// "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
// KIND, either express or implied.  See the License for the
// specific language governing permissions and limitations
// under the License.
import ballerina/log;
import ballerina/persist;
import ballerina/sql;

# The client used by the generated persist clients to abstract and 
# execute SQL queries that are required to perform CRUD operations.
public isolated client class SQLClient {

    private final sql:Client dbClient;

    private final string & readonly entityName;
    private final string & readonly tableName;
    private final string? & readonly schemaName;
    private final map<FieldMetadata> & readonly fieldMetadata;
    private final string[] & readonly keyFields;
    private final map<JoinMetadata> & readonly joinMetadata;
    private final DataSourceSpecifics & readonly dataSourceSpecifics;

    # Initializes the `SQLClient`.
    #
    # + dbClient - The `sql:Client`, which is used to execute SQL queries
    # + metadata - Metadata of the entity
    # + return - A `persist:Error` if the client creation fails
    public isolated function init(sql:Client dbClient, SQLMetadata & readonly metadata, DataSourceSpecifics & readonly dataSourceSpecifics = MYSQL_SPECIFICS) returns persist:Error? {
        self.entityName = metadata.entityName;
        self.tableName = metadata.tableName;
        self.fieldMetadata = metadata.fieldMetadata;
        self.keyFields = metadata.keyFields;
        self.schemaName = metadata.schemaName;
        self.dbClient = dbClient;
        if metadata.joinMetadata is map<JoinMetadata> {
            self.joinMetadata = <map<JoinMetadata> & readonly>metadata.joinMetadata;
        } else {
            self.joinMetadata = {};
        }
        self.dataSourceSpecifics = dataSourceSpecifics;
    }

    # Performs a batch SQL `INSERT` operation to insert entity instances into a table.
    #
    # + insertRecords - The entity records to be inserted into the table
    # + return - An `sql:ExecutionResult[]` containing the metadata of the query execution,
    # a `persist:AlreadyExistsError` if a record with the same unique value already exists,
    # a `persist:ConstraintViolationError` if the operation violates a foreign key constraint,
    # or a `persist:Error` if the operation fails due to another reason
    public isolated function runBatchInsertQuery(record {}[] insertRecords) returns sql:ExecutionResult[]|persist:Error {
        sql:ParameterizedQuery[] insertQueries = self.getInsertQueries(insertRecords);
        logQuery("SQL insert query: ", insertQueries);
        sql:ExecutionResult[]|sql:Error result = self.dbClient->batchExecute(insertQueries);

        if result is sql:Error {
            persist:Error? alreadyExistsError = self.getAlreadyExistsError(result);
            if alreadyExistsError is persist:Error {
                return alreadyExistsError;
            }
            if self.isConstraintViolation(result) {
                return <persist:ConstraintViolationError>error(result.message());
            }
            return <persist:Error>error(result.message());
        }

        return result;
    }

    # Performs an SQL `SELECT` operation to read a single entity record from the database.
    #
    # + rowType - The type description of the entity to be retrieved
    # + rowTypeWithIdFields - The type description of the entity to be retrieved with the key fields included
    # + key - The value of the key (to be used as the `WHERE` clauses)
    # + fields - The fields to be retrieved
    # + include - The relations to be retrieved (SQL `JOINs` to be performed)
    # + typeDescriptions - The type descriptions of the relations to be retrieved
    # + return - A record in the `rowType` type or a `persist:Error` if the operation fails
    public isolated function runReadByKeyQuery(typedesc<record {}> rowType, typedesc<record {}> rowTypeWithIdFields, anydata key, string[] fields = [], string[] include = [], typedesc<record {}>[] typeDescriptions = []) returns record {}|persist:Error {
        sql:ParameterizedQuery query = self.getSelectQuery(self.getSelectableFields(fields));

        foreach string joinKey in self.getJoinFields(include) {
            query = sql:queryConcat(query, check self.getJoinQuery(joinKey));
        }

        query = sql:queryConcat(query, check self.getWhereQuery(key));

        logQuery("SQL select query: ", query);

        record {}|error result = self.dbClient->queryRow(query, rowTypeWithIdFields);

        if result is sql:NoRowsError {
            return persist:getNotFoundError(self.entityName, key);
        }

        if result is record {} {
            check self.getManyRelations(result, fields, include, typeDescriptions);
            self.removeUnwantedFields(result, fields);
            result = result.cloneWithType(rowType);
        }

        if result is error {
            return <persist:Error>error(result.message());
        }

        return result;
    }

    # Performs an SQL `SELECT` operation to read multiple entity records from the database.
    #
    # + rowType - The type description of the entity to be retrieved
    # + fields - The fields to be retrieved
    # + include - The associations to be retrieved
    # + whereClause - The `WHERE` clause of the query
    # + orderByClause - The `ORDER BY` clause of the query
    # + limitClause - The `LIMIT` clause of the query
    # + groupByClause - The `GROUP BY` clause of the query
    # + offsetClause - The number of rows to skip
    # + return - A stream of records in the `rowType` type or a `persist:Error` if the operation fails
    public isolated function runReadQuery(typedesc<record {}> rowType, string[] fields = [], string[] include = [],
            sql:ParameterizedQuery whereClause = ``, sql:ParameterizedQuery orderByClause = ``,
            sql:ParameterizedQuery limitClause = ``, sql:ParameterizedQuery groupByClause = ``,
            sql:ParameterizedQuery offsetClause = ``)
                        returns stream<record {}, sql:Error?>|persist:Error|error {
        sql:ParameterizedQuery query;
        if self.getManyRelationFields(include).length() > 0 {
            query = self.getSelectQuery(self.getSelectableFields(fields));
        } else {
            query = self.getSelectQuery(self.getSelectableFieldsForNonManyRelation(fields));
        }
        foreach string joinKey in self.getJoinFields(include) {
            query = sql:queryConcat(query, check self.getJoinQuery(joinKey));
        }
        if (whereClause.strings.length() != 0) {
            query = sql:queryConcat(query, ` WHERE `, whereClause);
        }
        if (groupByClause.strings.length() != 0) {
            query = addClauseToQuery(query, groupByClause, ` GROUP BY `);
        }
        if (orderByClause.strings.length() != 0) {
            query = addClauseToQuery(query, orderByClause, ` ORDER BY `);
        }
        query = sql:queryConcat(query, check self.getPaginationClause(limitClause, offsetClause,
                orderByClause.strings.length() != 0));
        logQuery("SQL select query : ", query);
        stream<record {}, sql:Error?> resultStream = self.dbClient->query(query, rowType);
        return resultStream;
    }

    # Performs an SQL `SELECT` operation to read multiple entity records from the database and return them as a list.
    #
    # + rowsType - The type description of the array of entities to be retrieved
    # + rowType - The type description of the entity to be retrieved
    # + rowTypeWithIdFields - The type description of the entity to be retrieved with key fields included
    # + fields - The fields to be retrieved
    # + include - The associations to be retrieved
    # + whereClause - The `WHERE` clause of the query
    # + orderByClause - The `ORDER BY` clause of the query
    # + limitClause - The `LIMIT` clause of the query
    # + typeDescriptions - The type descriptions of the relations to be retrieved
    # + offsetClause - The number of rows to skip
    # + return - An array of records in the `rowType` type or a `persist:Error` if the operation fails
    public isolated function runReadQueryAsList(typedesc<record {}[]> rowsType, typedesc<record {}> rowType,
            typedesc<record {}> rowTypeWithIdFields, string[] fields = [], string[] include = [],
            sql:ParameterizedQuery whereClause = ``, sql:ParameterizedQuery orderByClause = ``,
            sql:ParameterizedQuery limitClause = ``, typedesc<record {}>[] typeDescriptions = [],
            sql:ParameterizedQuery offsetClause = ``)
                returns record {}[]|persist:Error {
        do {
            stream<record {}, sql:Error?> result = check self.runReadQuery(rowTypeWithIdFields, fields, include,
                whereClause, orderByClause, limitClause, offsetClause = offsetClause);

            // Wrap the raw SQL stream in a PersistSQLStream so that getManyRelations,
            // verifyEntityAssociation, and key-field removal are applied per row — identical
            // to the behaviour of the streaming path in SQLProcessor.query / PersistSQLStream.next().
            PersistSQLStream persistStreamObj = new (result, rowType, fields, include, typeDescriptions, self);
            stream<record {}, persist:Error?> persistStream = new (persistStreamObj);
            record {}[] rows = check from record {} row in persistStream
                select row;
            rows = check rows.cloneWithType(rowsType);
            return rows;
        } on fail error err {
            if err is persist:Error {
                return err;
            }
            return <persist:Error>error(err.message(), err.cause());
        }
    }

    # Performs an SQL `UPDATE` operation to update multiple entity records in the database.
    #
    # + key - the key of the entity
    # + updateRecord - the record to be updated
    # + return - `()` if the operation is performed successfully.
    # A `persist:ConstraintViolationError` if the operation violates a foreign key constraint.
    # A `persist:AlreadyExistsError` if another record already has the updated unique value.
    # A `persist:Error` if the operation fails due to another reason.
    public isolated function runUpdateQuery(anydata key, record {} updateRecord) returns persist:ConstraintViolationError|persist:AlreadyExistsError|persist:Error? {
        sql:ParameterizedQuery query = check self.getUpdateQuery(updateRecord);
        query = sql:queryConcat(query, check self.getWhereQuery(self.getKey(key)));
        logQuery("SQL update query: ", query);
        sql:ExecutionResult|sql:Error? e = self.dbClient->execute(query);
        if e is sql:Error {
            if self.isConstraintViolation(e) {
                return <persist:ConstraintViolationError>error(e.message());
            }
            persist:Error? alreadyExistsError = self.getAlreadyExistsError(e);
            if alreadyExistsError is persist:Error {
                return alreadyExistsError;
            }
            return <persist:Error>error(e.message());
        }
    }

    # Performs an SQL `DELETE` operation to delete an entity record from the database.
    #
    # + deleteKey - The key used to delete an entity record
    # + return - `()` if the operation is performed successfully,
    # a `persist:ConstraintViolationError` if other records still reference the record through a foreign key,
    # or a `persist:Error` if the operation fails due to another reason
    public isolated function runDeleteQuery(anydata deleteKey) returns persist:ConstraintViolationError|persist:Error? {
        sql:ParameterizedQuery query = self.getDeleteQuery();
        query = sql:queryConcat(query, check self.getWhereQuery(deleteKey));
        logQuery("SQL delete query: ", query);
        sql:ExecutionResult|sql:Error e = self.dbClient->execute(query);

        if e is sql:Error {
            if self.isConstraintViolation(e) {
                return <persist:ConstraintViolationError>error(e.message());
            }
            return <persist:Error>error(e.message());
        }
    }

    private isolated function isConstraintViolation(sql:Error e) returns boolean {
        return matchesError(e, self.dataSourceSpecifics.constraintViolationErrorCodes,
                self.dataSourceSpecifics.constraintViolationSqlStates, self.dataSourceSpecifics.constraintViolationErrorMessage);
    }

    # Retrieves the values of the 'many' side of an association.
    #
    # + 'object - The record to which the retrieved records should be appended
    # + fields - The fields to be retrieved
    # + include - The relations to be retrieved (SQL `JOINs` to be performed)
    # + typeDescriptions - The type descriptions of the relations to be retrieved
    # + return - `()` if the operation is performed successfully or a `persist:Error` if the operation fails
    public isolated function getManyRelations(anydata 'object, string[] fields, string[] include, typedesc<record {}>[] typeDescriptions) returns persist:Error? {
        if !('object is record {}) {
            return <persist:Error>error("The 'object' parameter should be a record");
        }

        foreach string joinKey in self.getManyRelationFields(include) {
            check self.getManyRelation('object, joinKey, fields, include, typeDescriptions);
        }
    }

    private isolated function getManyRelation(record {} 'object, string joinKey, string[] fields, string[] include, typedesc<record {}>[] typeDescriptions) returns persist:Error? {
        JoinMetadata joinMetadata = self.joinMetadata.get(joinKey);
        map<string> whereFilter = check self.getManyRelationWhereFilter('object, joinMetadata);
        typedesc<record {}> joinRelationTypedesc = self.getJoinRelationTypedescription(typeDescriptions, include, joinKey);

        sql:ParameterizedQuery query = sql:queryConcat(
            ` SELECT `, self.getManyRelationColumnNames(joinMetadata.fieldName, fields),
            ` FROM `, stringToParameterizedQuery(self.escape(joinMetadata.refTable)),
            ` WHERE`, check self.getWhereClauses(whereFilter, true)
        );
        logQuery("SQL select query : ", query);
        stream<record {}, sql:Error?> joinStream = self.dbClient->query(query, joinRelationTypedesc);
        record {}[]|error arr = from record {} item in joinStream
            select item;

        if arr is error {
            return <persist:Error>error(arr.message());
        }

        'object[joinMetadata.fieldName] = persist:convertToArray(joinRelationTypedesc, arr);
    }

    isolated function hasManyRelations(string[] include) returns boolean =>
        self.getManyRelationFields(include).length() > 0;

    isolated function getManyRelationsOfRows(record {}[] rows, string[] fields, string[] include, typedesc<record {}>[] typeDescriptions) returns persist:Error? {
        foreach string joinKey in self.getManyRelationFields(include) {
            JoinMetadata joinMetadata = self.joinMetadata.get(joinKey);
            boolean read = joinMetadata.refColumns.length() == 1
                && check self.getManyRelationOfRows(rows, joinKey, fields, include, typeDescriptions);
            if !read {
                foreach record {} row in rows {
                    check self.getManyRelation(row, joinKey, fields, include, typeDescriptions);
                }
            }
        }
    }

    private isolated function getManyRelationOfRows(record {}[] rows, string joinKey, string[] fields, string[] include,
            typedesc<record {}>[] typeDescriptions) returns boolean|persist:Error {
        JoinMetadata joinMetadata = self.joinMetadata.get(joinKey);
        typedesc<record {}> relationType = self.getJoinRelationTypedescription(typeDescriptions, include, joinKey);
        string column = joinMetadata.refColumns[0];
        // A related record with its own field named like the link field is read for each row.
        typedesc<record {}>? linkedType = createLinkedType(relationType, ROW_LINK);
        if linkedType is () {
            return false;
        }

        string linkField = check self.getFieldFromColumn(joinMetadata.joinColumns[0]);
        map<record {}[]> groups = {};
        string[] links = [];
        sql:Value[] values = [];
        foreach record {} row in rows {
            anydata value = row[linkField];
            if value !is sql:Value {
                return false;
            }
            string link = value.toString();
            links.push(link);
            if !groups.hasKey(link) {
                groups[link] = [];
                values.push(value);
            }
        }

        sql:ParameterizedQuery query = sql:queryConcat(
            ` SELECT `, self.getManyRelationColumnNames(joinMetadata.fieldName, fields),
            stringToParameterizedQuery(string `, ${self.escape(column)} AS ${self.escape(ROW_LINK)}`),
            ` FROM `, stringToParameterizedQuery(self.escape(joinMetadata.refTable)),
            ` WHERE `, stringToParameterizedQuery(self.escape(column)), ` IN (`, sql:arrayFlattenQuery(values), `)`
        );
        logQuery("SQL select query : ", query);
        stream<record {}, sql:Error?> joinStream = self.dbClient->query(query, linkedType);
        // The rows are matched by the string form of the link value. The database can match a link value that is
        // written differently from the value of the row, such as a string in another case or a decimal with another
        // scale. The related records are then read for each row, where the database does the matching.
        boolean matched = true;
        error? result = from record {} item in joinStream
            do {
                record {}[]? group = groups[item.remove(ROW_LINK).toString()];
                if group is () {
                    matched = false;
                } else {
                    group.push(item);
                }
            };
        if result is error {
            return <persist:Error>error(result.message());
        }
        if !matched {
            return false;
        }

        foreach int i in 0 ..< rows.length() {
            record {}[] related = [];
            foreach record {} item in groups.get(links[i]) {
                record {}|error converted = item.cloneWithType(relationType);
                if converted is error {
                    return <persist:Error>error(converted.message());
                }
                related.push(converted);
            }
            rows[i][joinMetadata.fieldName] = persist:convertToArray(relationType, related);
        }
        return true;
    }

    # Check whether associated entries exist for the given record.
    #
    # + 'object - The record to which the retrieved records should be appended
    # + fields - The fields to be retrieved
    # + include - The relations to be retrieved (SQL `JOINs` to be performed)
    # + return - `()` if the operation is performed successfully or a `persist:Error` if the operation fails
    public isolated function verifyEntityAssociation(anydata 'object, string[] fields, string[] include) returns persist:Error? {
        if 'object !is record {} {
            return error persist:Error("The 'object' parameter should be a record");
        }

        do {
            // check the values of included entities are ()
            foreach string joinKey in self.getJoinFields(include) {
                JoinMetadata joinMetadata = self.joinMetadata.get(joinKey);
                anydata associatedEntity = 'object.get(joinMetadata.fieldName);
                if associatedEntity is record {} {
                    // check if the fields are empty in the associated record.
                    map<anydata> nonEmptyAssocEntity = associatedEntity.filter(value => value != ());
                    // If the associated entity has non-empty fields, then the association is already verified.
                    if nonEmptyAssocEntity.length() > 0 {
                        continue;
                    }

                    // check if the associated record values contain the foreign fields, if so, we can skip the query.
                    boolean hasKeys = true;
                    foreach string refColumn in joinMetadata.refColumns {
                        if !associatedEntity.hasKey(refColumn) {
                            hasKeys = false;
                            break;
                        }
                    }
                    if hasKeys {
                        'object[joinMetadata.fieldName] = ();
                        continue;
                    }
                    // construct the query to check whether the associated entries are exists
                    sql:ParameterizedQuery query = ``;
                    map<string> whereFilter = check self.getManyRelationWhereFilter('object, joinMetadata);
                    query = sql:queryConcat(
                        ` SELECT COUNT(*) AS count`,
                        ` FROM `, stringToParameterizedQuery(self.escape(joinMetadata.refTable)),
                        ` WHERE`, check self.getWhereClauses(whereFilter, true)
                    );
                    // execute the query and check the count of the associated entries
                    int count = check self.dbClient->queryRow(query);
                    if count == 0 {
                        'object[joinMetadata.fieldName] = ();
                    }
                }
            }            
        } on fail error err {
            return error persist:Error(err.message(), err);
        }
    } 

    public isolated function getKeyFields() returns string[] {
        return self.keyFields;
    }

    private isolated function getAlreadyExistsError(sql:Error e) returns persist:AlreadyExistsError? {
        if !matchesError(e, self.dataSourceSpecifics.duplicateEntryErrorCodes,
                self.dataSourceSpecifics.duplicateEntrySqlStates, self.dataSourceSpecifics.duplicateEntryErrorMessage) {
            return;
        }
        string|persist:Error duplicateKey = getKeyFromAlreadyExistsErrorMessage(e.message(), self.dataSourceSpecifics.duplicateKeyStartIndicator, self.dataSourceSpecifics.duplicateKeyEndIndicator);
        if duplicateKey is persist:Error {
            return <persist:AlreadyExistsError>error(e.message());
        }
        return persist:getAlreadyExistsError(self.entityName, duplicateKey);
    }

    private isolated function getKey(anydata|record {} 'object) returns record {} {
        record {} keyRecord = {};

        if 'object is record {} {
            foreach string key in self.keyFields {
                keyRecord[key] = 'object[key];
            }
        } else {
            keyRecord[self.keyFields[0]] = 'object;
        }
        return keyRecord;
    }

    private isolated function getInsertQueryParams(record {} 'object) returns sql:ParameterizedQuery {
        sql:ParameterizedQuery params = `(`;
        int columnCount = 0;

        foreach string key in self.getInsertableFields() {
            if columnCount > 0 {
                params = sql:queryConcat(params, `,`);
            }
            params = sql:queryConcat(params, `${<sql:Value>'object[key]}`);
            columnCount = columnCount + 1;
        }
        params = sql:queryConcat(params, `)`);
        return params;
    }

    private isolated function getInsertColumnNames() returns sql:ParameterizedQuery {
        sql:ParameterizedQuery params = ` `;
        int columnCount = 0;

        foreach string key in self.getInsertableFields() {
            FieldMetadata fieldMetadata = self.fieldMetadata.get(key);
            if columnCount > 0 {
                params = sql:queryConcat(params, `, `);
            }

            params = sql:queryConcat(params, stringToParameterizedQuery(self.escape((<SimpleFieldMetadata>fieldMetadata).columnName)));
            columnCount = columnCount + 1;
        }
        return params;
    }

    private isolated function getSelectColumnNames(string[] selectableFields) returns sql:ParameterizedQuery {
        string[] columnNames = [];

        foreach string key in selectableFields {
            string fieldName = self.getFieldFromKey(key);
            FieldMetadata fieldMetadata = self.fieldMetadata.get(key);

            if fieldMetadata is SimpleFieldMetadata {
                //  column is in the current entity's table
                columnNames.push(self.escape(self.entityName) + "." + self.escape(fieldMetadata.columnName) + " AS " + self.escape(key));
            } else {
                // column is in another entity's table
                columnNames.push(self.escape(fieldName) + "." + self.escape(fieldMetadata.relation.refColumn ?: fieldMetadata.relation.refField) + " AS " + self.escape(fieldName + "." + fieldMetadata.relation.refField));
                
            }

        }
        return arrayToParameterizedQuery(columnNames);
    }

    private isolated function getManyRelationColumnNames(string prefix, string[] fields) returns sql:ParameterizedQuery {
        string[] columnNames = [];
        foreach string key in fields {
            if key.indexOf(prefix + "[].") is () {
                continue;
            }

            FieldMetadata fieldMetadata = self.fieldMetadata.get(key);
            if fieldMetadata is SimpleFieldMetadata {
                continue;
            }

            string refField = fieldMetadata.relation.refField;
            string refColumn = fieldMetadata.relation.refColumn ?: refField;
            if refColumn != refField {
                columnNames.push(self.escape(refColumn) + " AS " + self.escape(refField));
            } else {
                columnNames.push(self.escape(refColumn));
            }
        }
        return arrayToParameterizedQuery(columnNames);
    }

    private isolated function getPaginationClause(sql:ParameterizedQuery limitClause,
            sql:ParameterizedQuery offsetClause, boolean isOrdered) returns sql:ParameterizedQuery|persist:Error {
        boolean hasLimit = limitClause.strings.length() != 0;
        int? offset = offsetClause.strings.length() != 0 ? check getRowCount(offsetClause, "offsetClause") : ();
        PaginationSyntax syntax = self.dataSourceSpecifics.paginationSyntax;
        if syntax == OFFSET_FETCH {
            if !hasLimit && offset is () {
                return ``;
            }
            // `OFFSET ... FETCH` is only valid after an `ORDER BY`.
            sql:ParameterizedQuery clause = isOrdered ? `` : ` ORDER BY (SELECT NULL)`;
            clause = sql:queryConcat(clause, ` OFFSET ${offset ?: 0} ROWS`);
            if hasLimit {
                clause = sql:queryConcat(clause, ` FETCH NEXT `, limitClause, ` ROWS ONLY`);
            }
            return clause;
        }
        sql:ParameterizedQuery clause = ``;
        if hasLimit {
            clause = sql:queryConcat(` LIMIT `, limitClause);
        } else if offset is int && syntax == LIMIT_REQUIRED_WITH_OFFSET {
            // The largest `LIMIT` MySQL accepts, which it documents as "all remaining rows". It is
            // above the `BIGINT` range, so it cannot be bound.
            clause = ` LIMIT 18446744073709551615`;
        }
        if offset is int {
            clause = sql:queryConcat(clause, ` OFFSET ${offset}`);
        }
        return clause;
    }

    private isolated function getGetKeyWhereClauses(anydata key) returns sql:ParameterizedQuery|persist:Error {
        map<anydata> filter = {};

        if key is map<any> {
            filter = key;
        } else {
            filter[self.keyFields[0]] = key;
        }

        return check self.getWhereClauses(filter);
    }

    private isolated function getWhereClauses(map<anydata> filter, boolean ignoreFieldCheck = false) returns sql:ParameterizedQuery|persist:Error {
        sql:ParameterizedQuery query = ` `;

        string[] keys = filter.keys();
        foreach int i in 0 ..< keys.length() {
            if i > 0 {
                query = sql:queryConcat(query, ` AND `);
            }

            if ignoreFieldCheck {
                query = sql:queryConcat(query, stringToParameterizedQuery(self.escape(keys[i]) + " = '" + filter[keys[i]].toString() + "'"));
            } else {
                query = sql:queryConcat(query, stringToParameterizedQuery(self.escape(self.entityName) + "." + self.escape(self.getColumnFromField(keys[i]))), ` = ${<sql:Value>filter[keys[i]]}`);
            }
        }
        return query;
    }

    private isolated function getSetClauses(record {} 'object, string[] updateAssociations = []) returns sql:ParameterizedQuery|persist:Error {
        sql:ParameterizedQuery query = ` `;
        int count = 0;
        foreach string key in 'object.keys() {
            sql:ParameterizedQuery columnName = stringToParameterizedQuery(self.escape(self.getColumnFromField(key)));
            if count > 0 {
                query = sql:queryConcat(query, `, `);
            }
            query = sql:queryConcat(query, columnName, ` = ${<sql:Value>'object[key]}`);
            count = count + 1;
        }
        return query;
    }

    private isolated function getJoinFilters(string joinKey, string[] refFields, string[] joinColumns) returns sql:ParameterizedQuery|persist:Error {
        sql:ParameterizedQuery query = ` `;
        foreach int i in 0 ..< refFields.length() {
            if i > 0 {
                query = sql:queryConcat(query, ` AND `);
            }
            sql:ParameterizedQuery filterQuery = stringToParameterizedQuery(self.escape(joinKey) + "." + self.escape(refFields[i]) + " = " + self.escape(self.entityName) + "." + self.escape(joinColumns[i]));
            query = sql:queryConcat(query, filterQuery);
        }
        return query;
    }

    private isolated function getColumnFromField(string fieldName) returns string {
        SimpleFieldMetadata fieldMetadata = <SimpleFieldMetadata>self.fieldMetadata.get(fieldName);
        return fieldMetadata.columnName;
    }

    private isolated function getFieldFromColumn(string columnName) returns string|persist:Error {
        foreach string key in self.fieldMetadata.keys() {
            FieldMetadata fieldMetadata = self.fieldMetadata.get(key);
            if fieldMetadata is EntityFieldMetadata {
                continue;
            }

            if fieldMetadata.columnName == columnName {
                return key;
            }
        }

        return error persist:Error(string `A field corresponding to column '${columnName}' does not exist in entity '${self.entityName}'.`);
    }

    private isolated function getFieldFromKey(string key) returns string {
        int? splitIndex = key.indexOf(".");
        if splitIndex is () {
            return key;
        }
        return key.substring(0, splitIndex);
    }

    private isolated function getInsertQueries(record {}[] insertRecords) returns sql:ParameterizedQuery[] {
        return from record {} insertRecord in insertRecords
            select sql:queryConcat(`INSERT INTO `, stringToParameterizedQuery(self.getTableName()), ` (`, self.getInsertColumnNames(), ` ) `, `VALUES `, self.getInsertQueryParams(insertRecord));
    }

    private isolated function getSelectQuery(string[] selectableFields) returns sql:ParameterizedQuery {
        return sql:queryConcat(
            `SELECT `, self.getSelectColumnNames(selectableFields), ` FROM `, stringToParameterizedQuery(self.getTableName()), ` AS `, stringToParameterizedQuery(self.escape(self.entityName))
        );
    }

    private isolated function getWhereQuery(anydata key) returns sql:ParameterizedQuery|persist:Error {
        return sql:queryConcat(` WHERE `, check self.getGetKeyWhereClauses(key));
    }

    private isolated function getUpdateQuery(record {} updateRecord) returns sql:ParameterizedQuery|persist:Error {
        if self.dataSourceSpecifics.quoteOpen == MSSQL_SPECIFICS.quoteOpen {
            return sql:queryConcat(`UPDATE `, stringToParameterizedQuery(self.escape(self.entityName)), ` SET `, check self.getSetClauses(updateRecord), ` FROM `, stringToParameterizedQuery(self.getTableName()), ` `, stringToParameterizedQuery(self.escape(self.entityName)));
        }
        return sql:queryConcat(`UPDATE `, stringToParameterizedQuery(self.getTableName()), ` AS `, stringToParameterizedQuery(self.escape(self.entityName)), ` SET `, check self.getSetClauses(updateRecord));
    }

    private isolated function getDeleteQuery() returns sql:ParameterizedQuery {
        if self.dataSourceSpecifics.quoteOpen == MSSQL_SPECIFICS.quoteOpen {
            return sql:queryConcat(`DELETE `, stringToParameterizedQuery(self.escape(self.entityName)), ` FROM `, stringToParameterizedQuery(self.getTableName()), ` AS `, stringToParameterizedQuery(self.escape(self.entityName)));
        }
        return sql:queryConcat(`DELETE FROM `, stringToParameterizedQuery(self.getTableName()), ` AS `, stringToParameterizedQuery(self.escape(self.entityName)));
    }

    // Constructs table name with schema name if schema name is available
    private isolated function getTableName() returns string {
        string? schemaName = self.schemaName;
        if schemaName is () {
            return self.escape(self.tableName);
        }
        return string `${schemaName}.${self.escape(self.tableName)}`;
    }

    private isolated function getJoinFields(string[] include) returns string[] {
        string[] joinFields = [];
        foreach string joinKey in self.joinMetadata.keys() {
            JoinMetadata joinMetadata = self.joinMetadata.get(joinKey);
            if include.indexOf(joinKey) != () && (joinMetadata.'type == ONE_TO_ONE || joinMetadata.'type == ONE_TO_MANY) {
                joinFields.push(joinKey);
            }
        }
        return joinFields;
    }

    private isolated function getManyRelationFields(string[] include) returns string[] {
        return from string joinKey in self.joinMetadata.keys()
            let JoinMetadata joinMetadata = self.joinMetadata.get(joinKey)
            where include.indexOf(joinKey) != () && joinMetadata.'type == MANY_TO_ONE
            select joinKey;
    }

    private isolated function getManyRelationWhereFilter(record {} 'object, JoinMetadata joinMetadata) returns map<string>|persist:Error {
        map<string> whereFilter = {};
        foreach int i in 0 ..< joinMetadata.refColumns.length() {
            whereFilter[joinMetadata.refColumns[i]] = 'object[check self.getFieldFromColumn(joinMetadata.joinColumns[i])].toString();
        }
        return whereFilter;
    }

    private isolated function getJoinQuery(string joinKey) returns sql:ParameterizedQuery|persist:Error {
        JoinMetadata joinMetadata = self.joinMetadata.get(joinKey);
        string refSchema = joinMetadata.refSchema ?: "";
        refSchema = joinMetadata.refSchema != () ? string `${refSchema}.` : refSchema;
        return sql:queryConcat(` LEFT JOIN `, stringToParameterizedQuery(string `${refSchema}${self.escape(joinMetadata.refTable)} ${self.escape(joinKey)}`),
                                ` ON `, check self.getJoinFilters(joinKey, joinMetadata.refColumns, <string[]>joinMetadata.joinColumns));
    }

    private isolated function getJoinRelationTypedescription(typedesc<record {}>[] typedescriptions, string[] include, string joinKey) returns typedesc<record {}> {
        return typedescriptions[<int>include.indexOf(joinKey)];
    }

    private isolated function removeUnwantedFields(record {} 'object, string[] fields) {
        foreach string keyField in self.keyFields {
            if fields.indexOf(keyField) is () {
                _ = 'object.remove(keyField);
            }
        }
    }

    private isolated function getInsertableFields() returns string[] {
        return from string key in self.fieldMetadata.keys()
            let FieldMetadata metadataField = self.fieldMetadata.get(key)
            where metadataField is SimpleFieldMetadata && !metadataField.dbGenerated
            select key;
    }

    private isolated function getSelectableFields(string[] fields) returns string[] {
        return from string key in self.fieldMetadata.keys()
            where (fields.indexOf(key) != () || self.keyFields.indexOf(key) != ()) && !key.includes("[]")
            select key;
    }

    private isolated function getSelectableFieldsForNonManyRelation(string[] fields) returns string[] {
        return from string key in fields
            where (fields.indexOf(key) != () || self.keyFields.indexOf(key) != ()) && !key.includes("[]")
            select key;
    }

    private isolated function escape(string value) returns string {
        if (value.startsWith("'")) {
            return self.dataSourceSpecifics.quoteOpen + value.substring(1) + self.dataSourceSpecifics.quoteClose;
        }
        return self.dataSourceSpecifics.quoteOpen + value + self.dataSourceSpecifics.quoteClose;
    }
}

isolated function addClauseToQuery(sql:ParameterizedQuery query, sql:ParameterizedQuery clauseQuery, sql:ParameterizedQuery sqlKeyword) returns sql:ParameterizedQuery {
    if (clauseQuery.insertions.length() == 0) {
        return sql:queryConcat(query, sqlKeyword, clauseQuery);
    } else {
        string queryInString = "";
        string[] queryStrings = clauseQuery.strings;
        int i = 0;
        foreach sql:Value insertion in clauseQuery.insertions {
            queryInString += queryStrings[i] + string `${insertion.toString()}`;
            i += 1;
        }
        queryInString += queryStrings[i];
        sql:ParameterizedQuery queryString = ``;
        queryString.strings = [queryInString];
        return sql:queryConcat(query, sqlKeyword, queryString);
    }
}

isolated function logQuery(string msg, sql:ParameterizedQuery|sql:ParameterizedQuery[] queries) {
    if queries is sql:ParameterizedQuery[] {
        foreach sql:ParameterizedQuery query in queries {
            logQuery(msg, query);
        }
        return;
    }
    string stringValue = queries.strings.toBalString();
    foreach sql:Value insertion in queries.insertions {
        string:RegExp reg = re `","`;
        stringValue = reg.replace(stringValue, string `${insertion.toString()}`);
    }
    log:printDebug(msg + stringValue);
}
