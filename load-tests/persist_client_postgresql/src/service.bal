// Copyright (c) 2026 WSO2 LLC. (http://www.wso2.org) All Rights Reserved.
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

import ballerina/http;
import ballerina/persist;
import ballerina/time;

configurable int servicePort = 9291;

type OrderRow record {|
    int id;
    string status;
    decimal total;
    time:Date placedOn;
    int customerId;
|};

type OrderWithCustomer record {|
    int id;
    string status;
    decimal total;
    record {|
        int id;
        string name;
        string email;
        string country;
        int tier;
    |} customer;
|};

type OrderWithItems record {|
    int id;
    string status;
    decimal total;
    record {|
        int id;
        string sku;
        int quantity;
        decimal price;
        int salesorderId;
        int productId;
    |}[] items;
|};

type ItemWithProduct record {|
    int id;
    int quantity;
    record {|
        int id;
        string name;
    |} product;
|};

type ProductWithItems record {|
    int id;
    string name;
    record {|
        int id;
        string sku;
        int quantity;
        decimal price;
        int salesorderId;
        int productId;
    |}[] orderItems;
|};

type ShipmentRow record {|
    int id;
    string carrier;
    string trackingNo;
    time:Date shippedOn;
    int salesorderId;
|};

type ShipmentWithOrder record {|
    int id;
    string carrier;
    OrderRow salesOrder;
|};

type OrderWithShipment record {|
    int id;
    string status;
    ShipmentRow shipment?;
|};

type CustomerWithOrders record {|
    int id;
    string name;
    OrderRow[] orders;
|};

type ItemWithOrder record {|
    int id;
    int quantity;
    record {|
        int id;
        string status;
    |} salesOrder;
|};

type ProductNarrow record {|
    int id;
    string name;
    int num01;
|};


final Client persistClient = check new;

// The persist client called directly, with the same queries the data service scenarios produce.
service /bare on new http:Listener(servicePort) {

    resource function get get_by_key/[int id]() returns OrderRow|error {
        return persistClient->/salesorders/[id];
    }

    resource function get list(int size, int offset) returns OrderRow[]|error {
        stream<OrderRow, persist:Error?> rows = persistClient->/salesorders(
            orderByClause = `"SalesOrder"."id"`, limitClause = `${size}`, offsetClause = `${offset}`);
        return from OrderRow row in rows
            select row;
    }

    resource function get filter_sort(int size, int offset) returns OrderRow[]|error {
        stream<OrderRow, persist:Error?> rows = persistClient->/salesorders(
            whereClause = `"SalesOrder"."status" = ${"PAID"}`, orderByClause = `"SalesOrder"."placedOn" DESC, "SalesOrder"."id"`,
            limitClause = `${size}`, offsetClause = `${offset}`);
        return from OrderRow row in rows
            select row;
    }

    resource function get to_one/[int id]() returns OrderWithCustomer|error {
        return persistClient->/salesorders/[id];
    }

    resource function get to_many(int size, int offset) returns OrderWithItems[]|error {
        stream<OrderWithItems, persist:Error?> rows = persistClient->/salesorders(
            orderByClause = `"SalesOrder"."id"`, limitClause = `${size}`, offsetClause = `${offset}`);
        return from OrderWithItems row in rows
            select row;
    }

    resource function get many_to_many/[int orderId]() returns ItemWithProduct[]|error {
        stream<ItemWithProduct, persist:Error?> rows = persistClient->/orderitems(
            whereClause = `"OrderItem"."salesorderId" = ${orderId}`);
        return from ItemWithProduct row in rows
            select row;
    }

    resource function get many_to_many_rev/[int id]() returns ProductWithItems|error {
        return persistClient->/products/[id];
    }

    resource function get one_one_fk/[int id]() returns ShipmentWithOrder|error {
        return persistClient->/shipments/[id];
    }

    resource function get one_one_fk_list(int size, int offset) returns ShipmentWithOrder[]|error {
        stream<ShipmentWithOrder, persist:Error?> rows = persistClient->/shipments(
            orderByClause = `"Shipment"."id"`, limitClause = `${size}`, offsetClause = `${offset}`);
        return from ShipmentWithOrder row in rows
            select row;
    }

    resource function get one_one_inv/[int id]() returns OrderWithShipment|error {
        return persistClient->/salesorders/[id];
    }

    resource function get one_one_inv_list(int size, int offset) returns OrderWithShipment[]|error {
        stream<OrderWithShipment, persist:Error?> rows = persistClient->/salesorders(
            orderByClause = `"SalesOrder"."id"`, limitClause = `${size}`, offsetClause = `${offset}`);
        return from OrderWithShipment row in rows
            select row;
    }

    resource function get to_one_list(int size, int offset) returns OrderWithCustomer[]|error {
        stream<OrderWithCustomer, persist:Error?> rows = persistClient->/salesorders(
            orderByClause = `"SalesOrder"."id"`, limitClause = `${size}`, offsetClause = `${offset}`);
        return from OrderWithCustomer row in rows
            select row;
    }

    resource function get one_many/[int id]() returns CustomerWithOrders|error {
        return persistClient->/customers/[id];
    }

    resource function get many_many_rev/[int productId]() returns ItemWithOrder[]|error {
        stream<ItemWithOrder, persist:Error?> rows = persistClient->/orderitems(
            whereClause = `"OrderItem"."productId" = ${productId}`);
        return from ItemWithOrder row in rows
            select row;
    }

    resource function get wide_2_fields(int size, int offset) returns ProductNarrow[]|error {
        stream<ProductNarrow, persist:Error?> rows = persistClient->/products(
            orderByClause = `"Product"."id"`, limitClause = `${size}`, offsetClause = `${offset}`);
        return from ProductNarrow row in rows
            select row;
    }

    resource function get wide_all(int size, int offset) returns Product[]|error {
        stream<Product, persist:Error?> rows = persistClient->/products(
            orderByClause = `"Product"."id"`, limitClause = `${size}`, offsetClause = `${offset}`);
        return from Product row in rows
            select row;
    }

    resource function post create(CustomerInsert payload) returns int[]|error {
        return persistClient->/customers.post([payload]);
    }

    resource function patch patch/[int id](CustomerUpdate payload) returns Customer|error {
        return persistClient->/customers/[id].put(payload);
    }
}
