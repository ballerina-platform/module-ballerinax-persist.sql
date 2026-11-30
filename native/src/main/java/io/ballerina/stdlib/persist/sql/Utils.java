/*
 *  Copyright (c) 2023, WSO2 LLC. (http://www.wso2.org) All Rights Reserved.
 *
 *  WSO2 LLC. licenses this file to you under the Apache License,
 *  Version 2.0 (the "License"); you may not use this file except
 *  in compliance with the License.
 *  You may obtain a copy of the License at
 *
 *  http://www.apache.org/licenses/LICENSE-2.0
 *
 *  Unless required by applicable law or agreed to in writing,
 *  software distributed under the License is distributed on an
 *  "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
 *  KIND, either express or implied.  See the License for the
 *  specific language governing permissions and limitations
 *  under the License.
 */

package io.ballerina.stdlib.persist.sql;

import io.ballerina.runtime.api.creators.TypeCreator;
import io.ballerina.runtime.api.creators.ValueCreator;
import io.ballerina.runtime.api.types.ArrayType;
import io.ballerina.runtime.api.types.Field;
import io.ballerina.runtime.api.types.PredefinedTypes;
import io.ballerina.runtime.api.types.RecordType;
import io.ballerina.runtime.api.types.Type;
import io.ballerina.runtime.api.types.TypeTags;
import io.ballerina.runtime.api.utils.StringUtils;
import io.ballerina.runtime.api.utils.TypeUtils;
import io.ballerina.runtime.api.utils.ValueUtils;
import io.ballerina.runtime.api.values.BArray;
import io.ballerina.runtime.api.values.BError;
import io.ballerina.runtime.api.values.BMap;
import io.ballerina.runtime.api.values.BObject;
import io.ballerina.runtime.api.values.BStream;
import io.ballerina.runtime.api.values.BString;
import io.ballerina.runtime.api.values.BTypedesc;
import io.ballerina.stdlib.persist.Constants.TimeTypes;

import java.util.Arrays;
import java.util.List;

import static io.ballerina.stdlib.persist.ErrorGenerator.getBasicPersistError;
import static io.ballerina.stdlib.persist.Utils.getRecordTypeWithKeyFields;
import static io.ballerina.stdlib.persist.sql.Constants.PERSIST_SQL_STREAM;
import static io.ballerina.stdlib.persist.sql.ModuleUtils.getModule;

/**
 * This class provides the SQL util methods for persistence.
 *
 * @since 1.1.0
 */
public class Utils {

    private static final List<String> TIME_RECORD_TYPES = List.of(TimeTypes.CIVIL, TimeTypes.DATE_RECORD,
            TimeTypes.TIME_RECORD, TimeTypes.UTC);

    private static BObject createPersistSQLStream(BStream sqlStream, BTypedesc targetType, BArray fields,
                                                  BArray includes, BArray typeDescriptions, BObject persistClient,
                                                  BError persistError) {
        return ValueCreator.createObjectValue(getModule(), PERSIST_SQL_STREAM,
                sqlStream, targetType, fields, includes, typeDescriptions, persistClient, persistError);
    }

    private static BStream createPersistSQLStreamValue(BTypedesc targetType, BObject persistSQLStream) {
        RecordType streamConstraint =
                (RecordType) TypeUtils.getReferredType(targetType.getDescribingType());
        return ValueCreator.createStreamValue(
                TypeCreator.createStreamType(streamConstraint, PredefinedTypes.TYPE_NULL), persistSQLStream);
    }

    public static BStream createPersistSQLStreamValue(BStream sqlStream, BTypedesc targetType, BArray fields,
                                                      BArray includes, BArray typeDescriptions, BObject persistClient,
                                                      BError persistError) {
        BObject persistSQLStream = createPersistSQLStream(sqlStream, targetType, fields, includes, typeDescriptions,
                persistClient, persistError);
        return createPersistSQLStreamValue(targetType, persistSQLStream);
    }

    public static BError wrapSQLError(BError sqlError) {
        return getBasicPersistError(sqlError.getErrorMessage().toString());
    }

    public static BObject createPersistNativeSQLStream(BStream sqlStream, BError error) {
        return ValueCreator.createObjectValue(getModule(),
                io.ballerina.stdlib.persist.sql.Constants.PERSIST_NATIVE_SQL_STREAM, sqlStream, error);
    }

    /**
     * Tells whether the module of a record type holds a compiled value class for it. A record type created at run
     * time has none, so `cloneWithType` cannot create its values.
     *
     * @param targetType the record type
     * @return whether a value of the type can be created by its name
     */
    public static boolean hasValueClass(BTypedesc targetType) {
        Type type = TypeUtils.getImpliedType(targetType.getDescribingType());
        if (type.getPackage() == null) {
            return false;
        }
        try {
            ValueCreator.createRecordValue(type.getPackage(), type.getName());
            return true;
        } catch (RuntimeException e) {
            return false;
        }
    }

    /**
     * Creates the value of a record type that has no compiled value class from a row. Each field is converted as
     * `cloneWithType` converts it, and a related record or a list of them is created in the same way as the row.
     *
     * @param row        the row, holding the fields of the type
     * @param targetType the record type
     * @return the record, or the error of the field that cannot be converted
     */
    public static Object createRecord(BMap<BString, Object> row, BTypedesc targetType) {
        try {
            return createRecord(row, (RecordType) TypeUtils.getImpliedType(targetType.getDescribingType()));
        } catch (BError e) {
            return e;
        }
    }

    /**
     * Creates the list of the records of a record type that has no compiled value class.
     *
     * @param records    the records, as `createRecord` creates them
     * @param targetType the record type
     * @return the records in an array of the type
     */
    public static BArray createArray(BArray records, BTypedesc targetType) {
        return ValueCreator.createArrayValue(Arrays.copyOf(records.getValues(), records.size()),
                TypeCreator.createArrayType(targetType.getDescribingType(), false));
    }

    /**
     * Creates the array type of a record type. The array type of a type that has no compiled value class is not
     * taken from the cache of the runtime, which holds one array type for every name of a member type.
     *
     * @param targetType the record type
     * @return the array type
     */
    public static ArrayType createArrayType(BTypedesc targetType) {
        return hasValueClass(targetType) ? TypeCreator.createArrayType(targetType.getDescribingType())
                : TypeCreator.createArrayType(targetType.getDescribingType(), false);
    }

    /**
     * Creates the related records of a row from their rows, as values of the type of the row's relation field,
     * which has no compiled value class.
     *
     * @param row     the row that holds the relation field
     * @param field   the relation field
     * @param related the rows of the related records
     * @return the related records, or the error of the field that cannot be converted
     */
    public static Object createRelatedRecords(BMap<BString, Object> row, BString field, BArray related) {
        RecordType type = (RecordType) TypeUtils.getImpliedType(row.getType());
        try {
            return createFieldValue(related, type.getFields().get(field.getValue()).getFieldType());
        } catch (BError e) {
            return e;
        }
    }

    /**
     * Returns the type to read the rows of a record type that has no compiled value class with: an anonymous stream
     * constraint with its fields, which `ballerina/sql` creates without one.
     *
     * @param targetType the record type
     * @return the type of the rows
     */
    public static BTypedesc getRowType(BTypedesc targetType) {
        RecordType type = (RecordType) TypeUtils.getImpliedType(targetType.getDescribingType());
        return ValueCreator.createTypedescValue(getRecordTypeWithKeyFields(
                ValueCreator.createArrayValue(new BString[0]), type));
    }

    private static BMap<BString, Object> createRecord(BMap<BString, Object> row, RecordType type) {
        BMap<BString, Object> value = ValueCreator.createRecordValue(type);
        for (Field field : type.getFields().values()) {
            BString name = StringUtils.fromString(field.getFieldName());
            if (row.containsKey(name)) {
                value.put(name, createFieldValue(row.get(name), field.getFieldType()));
            }
        }
        return value;
    }

    @SuppressWarnings("unchecked")
    private static Object createFieldValue(Object value, Type fieldType) {
        Type type = TypeUtils.getImpliedType(fieldType);
        if (value instanceof BMap<?, ?> related && isEntityType(type)) {
            return createRecord((BMap<BString, Object>) related, (RecordType) type);
        }
        if (value instanceof BArray rows && type.getTag() == TypeTags.ARRAY_TAG) {
            Type elementType = TypeUtils.getImpliedType(((ArrayType) type).getElementType());
            if (isEntityType(elementType)) {
                Object[] values = new Object[rows.size()];
                for (int i = 0; i < values.length; i++) {
                    values[i] = createRecord((BMap<BString, Object>) rows.get(i), (RecordType) elementType);
                }
                return ValueCreator.createArrayValue(values, (ArrayType) type);
            }
        }
        return ValueUtils.convert(value, fieldType);
    }

    private static boolean isEntityType(Type type) {
        // The `ballerina/time` records are values of a field; every other record is a related entity.
        return type.getTag() == TypeTags.RECORD_TYPE_TAG && !TIME_RECORD_TYPES.contains(type.getName());
    }
}
