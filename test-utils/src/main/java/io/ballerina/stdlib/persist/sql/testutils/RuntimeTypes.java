/*
 *  Copyright (c) 2026, WSO2 LLC. (http://www.wso2.com) All Rights Reserved.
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

package io.ballerina.stdlib.persist.sql.testutils;

import io.ballerina.runtime.api.creators.TypeCreator;
import io.ballerina.runtime.api.creators.ValueCreator;
import io.ballerina.runtime.api.types.ArrayType;
import io.ballerina.runtime.api.types.Field;
import io.ballerina.runtime.api.types.RecordType;
import io.ballerina.runtime.api.types.Type;
import io.ballerina.runtime.api.types.TypeTags;
import io.ballerina.runtime.api.utils.TypeUtils;
import io.ballerina.runtime.api.values.BArray;
import io.ballerina.runtime.api.values.BTypedesc;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Builds record types at run time, which have no compiled value class, for the tests.
 */
public final class RuntimeTypes {

    private RuntimeTypes() {
    }

    /**
     * Builds a record type with some of the fields of a record type.
     *
     * @param targetType the record type
     * @param fields     the fields to keep, each a field name or `relation.field`
     * @return the type, with a type of the same kind for each relation
     */
    public static BTypedesc selectFields(BTypedesc targetType, BArray fields) {
        RecordType type = (RecordType) TypeUtils.getImpliedType(targetType.getDescribingType());
        return ValueCreator.createTypedescValue(select(type, List.of(fields.getStringArray())));
    }

    private static RecordType select(RecordType type, List<String> names) {
        Map<String, Field> selected = new LinkedHashMap<>();
        Map<String, List<String>> related = new LinkedHashMap<>();
        for (String name : names) {
            int dot = name.indexOf('.');
            if (dot < 0) {
                selected.put(name, type.getFields().get(name));
            } else {
                related.computeIfAbsent(name.substring(0, dot), key -> new ArrayList<>())
                        .add(name.substring(dot + 1));
            }
        }
        related.forEach((name, relatedNames) -> {
            Field field = type.getFields().get(name);
            Type fieldType = TypeUtils.getImpliedType(field.getFieldType());
            Type relatedType = fieldType.getTag() == TypeTags.ARRAY_TAG
                    ? TypeCreator.createArrayType(select((RecordType) TypeUtils.getImpliedType(
                            ((ArrayType) fieldType).getElementType()), relatedNames))
                    : select((RecordType) fieldType, relatedNames);
            selected.put(name, TypeCreator.createField(relatedType, name, field.getFlags()));
        });
        // The runtime caches array types by the name of their member type, so the name tells the fields apart.
        return TypeCreator.createRecordType("$anon$" + type.getName() + "$" + String.join(",", names),
                type.getPackage(), type.getFlags(), selected, null, true, type.getTypeFlags());
    }
}
