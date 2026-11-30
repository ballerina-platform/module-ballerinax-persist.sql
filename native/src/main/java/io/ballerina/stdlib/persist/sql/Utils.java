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

import java.util.Arrays;

import static io.ballerina.stdlib.persist.ErrorGenerator.getBasicPersistError;
import static io.ballerina.stdlib.persist.sql.Constants.PERSIST_SQL_STREAM;
import static io.ballerina.stdlib.persist.sql.ModuleUtils.getModule;

/**
 * This class provides the SQL util methods for persistence.
 *
 * @since 1.1.0
 */
public class Utils {

    // The prefix of the name of a record type that `ballerina/dataservice` builds at run time.
    private static final String DATA_SERVICE_TYPE_PREFIX = "$anon$DataserviceDynamicRec$";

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
     * Tells whether a record type is one that `ballerina/dataservice` builds at run time for a read that names its
     * fields. Such a type has no compiled value class, so `cloneWithType` cannot create its values.
     *
     * @param targetType the record type
     * @return whether the type is a data service type
     */
    public static boolean isDataServiceType(BTypedesc targetType) {
        return isDataServiceType(TypeUtils.getImpliedType(targetType.getDescribingType()));
    }

    /**
     * Creates the value of a data service type from a row. Each field is converted as `cloneWithType` converts it,
     * and a related record is created in the same way as the row.
     *
     * @param row        the row, holding the fields of the type
     * @param targetType the data service type
     * @return the record, or the error of the field that cannot be converted
     */
    public static Object createDataServiceRecord(BMap<BString, Object> row, BTypedesc targetType) {
        try {
            return createRecord(row, (RecordType) TypeUtils.getImpliedType(targetType.getDescribingType()));
        } catch (BError e) {
            return e;
        }
    }

    /**
     * Creates the list of the records of a data service type.
     *
     * @param records    the records, as `createDataServiceRecord` creates them
     * @param targetType the data service type
     * @return the records in an array of the type
     */
    public static BArray createDataServiceRecords(BArray records, BTypedesc targetType) {
        return ValueCreator.createArrayValue(Arrays.copyOf(records.getValues(), records.size()),
                TypeCreator.createArrayType(targetType.getDescribingType(), false));
    }

    /**
     * Creates the array type of a record type. The array type of a data service type is not taken from the cache of
     * the runtime, which holds one array type for every name of a member type.
     *
     * @param targetType the record type
     * @return the array type
     */
    public static ArrayType createArrayType(BTypedesc targetType) {
        return isDataServiceType(targetType) ? TypeCreator.createArrayType(targetType.getDescribingType(), false)
                : TypeCreator.createArrayType(targetType.getDescribingType());
    }

    private static boolean isDataServiceType(Type type) {
        return type.getTag() == TypeTags.RECORD_TYPE_TAG && type.getName() != null
                && type.getName().startsWith(DATA_SERVICE_TYPE_PREFIX);
    }

    private static BMap<BString, Object> createRecord(BMap<BString, Object> row, RecordType type) {
        // Every field of a data service type is optional and has no default value, so a field the row lacks is
        // left out.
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
        if (value instanceof BMap<?, ?> related && isDataServiceType(type)) {
            return createRecord((BMap<BString, Object>) related, (RecordType) type);
        }
        return ValueUtils.convert(value, fieldType);
    }
}
