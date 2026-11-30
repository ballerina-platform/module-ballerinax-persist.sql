// Copyright (c) 2026 WSO2 LLC. (http://www.wso2.com).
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

import ballerina/persist;
import ballerina/test;

@test:Config {
    groups: ["runtime-type", "postgresql"],
    dependsOn: [postgresqlEmployeeRelationsTest, postgresqlDepartmentRelationsReadAsListTest]
}
function postgresqlRuntimeTypeFieldsTest() returns error? {
    PostgreSQLRainierClient rainierClient = check new ();
    EmployeeTargetType targetType = selectFields(EmployeeWithRelations, ["lastName", "gender", "hireDate"]);

    stream<EmployeeWithRelations, persist:Error?> employeeStream = rainierClient->/employees(targetType);
    EmployeeWithRelations[] employees = check from EmployeeWithRelations employee in employeeStream
        select employee;
    EmployeeWithRelations expected = {lastName: "Doe", gender: FEMALE, hireDate: {year: 2022, month: 6, day: 1}};
    test:assertTrue(employees.indexOf(expected) is int, "Expected employee not found.");
    foreach EmployeeWithRelations employee in employees {
        test:assertEquals(employee.keys(), ["lastName", "gender", "hireDate"]);
    }

    EmployeeWithRelations retrieved = check rainierClient->/employees/["employee-12"](targetType);
    test:assertEquals(retrieved, expected);
    check rainierClient.close();
}

@test:Config {
    groups: ["runtime-type", "postgresql"],
    dependsOn: [postgresqlEmployeeRelationsTest, postgresqlDepartmentRelationsReadAsListTest]
}
function postgresqlRuntimeTypeToOneTest() returns error? {
    PostgreSQLRainierClient rainierClient = check new ();
    EmployeeTargetType targetType = selectFields(EmployeeWithRelations,
            ["empNo", "firstName", "department.deptName", "workspace.workspaceId", "workspace.workspaceType"]);
    EmployeeWithRelations expected = {
        empNo: "employee-21",
        firstName: "Tom",
        department: {deptName: "Marketing"},
        workspace: {workspaceId: "workspace-22", workspaceType: "medium"}
    };

    stream<EmployeeWithRelations, persist:Error?> employeeStream = rainierClient->/employees(targetType);
    EmployeeWithRelations[] employees = check from EmployeeWithRelations employee in employeeStream
        select employee;
    test:assertTrue(employees.indexOf(expected) is int, "Expected employee not found.");

    EmployeeWithRelations retrieved = check rainierClient->/employees/["employee-21"](targetType);
    test:assertEquals(retrieved, expected);
    test:assertEquals(retrieved.keys(), ["empNo", "firstName", "department", "workspace"]);
    check rainierClient.close();
}

@test:Config {
    groups: ["runtime-type", "postgresql"],
    dependsOn: [postgresqlEmployeeRelationsTest, postgresqlDepartmentRelationsReadAsListTest]
}
function postgresqlRuntimeTypeToManyTest() returns error? {
    PostgreSQLRainierClient rainierClient = check new ();
    DepartmentTargetType targetType = selectFields(DepartmentWithRelations,
            ["deptName", "employees.firstName", "employees.gender"]);
    DepartmentWithRelations expected = {
        deptName: "Marketing",
        employees: [{firstName: "Tom", gender: MALE}, {firstName: "Jane", gender: FEMALE}]
    };

    stream<DepartmentWithRelations, persist:Error?> departmentStream = rainierClient->/departments(targetType);
    DepartmentWithRelations[] departments = check from DepartmentWithRelations department in departmentStream
        select department;
    test:assertTrue(departments.indexOf(expected) is int, "Expected department not found.");

    DepartmentWithRelations[] listed = check rainierClient->/departments/list(targetType);
    test:assertEquals(listed, departments);

    DepartmentWithRelations retrieved = check rainierClient->/departments/["department-12"](targetType);
    test:assertEquals(retrieved, expected);
    check rainierClient.close();
}

@test:Config {
    groups: ["runtime-type", "postgresql"],
    dependsOn: [postgresqlEmployeeRelationsTest, postgresqlDepartmentRelationsReadAsListTest]
}
function postgresqlRuntimeTypeNotFoundTest() returns error? {
    PostgreSQLRainierClient rainierClient = check new ();
    EmployeeTargetType targetType = selectFields(EmployeeWithRelations, ["firstName", "department.deptName"]);
    EmployeeWithRelations|persist:Error retrieved = rainierClient->/employees/["invalid-employee-id"](targetType);
    test:assertTrue(retrieved is persist:NotFoundError);
    check rainierClient.close();
}
