// Copyright (c) 2024 WSO2 LLC. (http://www.wso2.org).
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

// More buildings than are read ahead, so that the workspaces are read in many batches and over two reads.
const BATCH_BUILDING_COUNT = 1005;
const BATCH_BUILDING_PREFIX = "batch-";

type BuildingWithWorkspaceIds record {|
    string buildingCode;
    record {|
        string workspaceId;
    |}[] workspaces;
|};

function batchBuildingCode(int i) returns string => BATCH_BUILDING_PREFIX + i.toString().padZero(4);

function batchBuildings() returns Building[] =>
    from int i in 0 ..< BATCH_BUILDING_COUNT
    select {
        buildingCode: batchBuildingCode(i),
        city: "Colombo",
        state: "Western Province",
        country: "Sri Lanka",
        postalCode: "10370",
        'type: "rented"
    };

// Every third building has no workspaces, and the others have two.
function batchWorkspaces() returns Workspace[] =>
    from int i in 0 ..< BATCH_BUILDING_COUNT
    where i % 3 != 0
    from int j in 0 ..< 2
    select {
        workspaceId: string `${batchBuildingCode(i)}-${j}`,
        workspaceType: "small",
        locationBuildingCode: batchBuildingCode(i)
    };

function assertBatchBuildings(stream<BuildingWithWorkspaceIds, persist:Error?> buildingStream) returns error? {
    map<string[]> workspaceIds = {};
    check from BuildingWithWorkspaceIds building in buildingStream
        where building.buildingCode.startsWith(BATCH_BUILDING_PREFIX)
        do {
            workspaceIds[building.buildingCode] = (from var workspace in building.workspaces
                select workspace.workspaceId).sort();
        };
    test:assertEquals(workspaceIds.length(), BATCH_BUILDING_COUNT);
    foreach int i in 0 ..< BATCH_BUILDING_COUNT {
        string code = batchBuildingCode(i);
        string[] expected = i % 3 == 0 ? [] : [string `${code}-0`, string `${code}-1`];
        test:assertEquals(workspaceIds[code], expected);
    }
}

@test:Config {
    groups: ["building", "h2"]
}
function h2ManyRelationBatchTest() returns error? {
    H2RainierClient rainierClient = check new ();
    Building[] buildings = batchBuildings();
    Workspace[] workspaces = batchWorkspaces();
    _ = check rainierClient->/buildings.post(buildings);
    _ = check rainierClient->/workspaces.post(workspaces);

    stream<BuildingWithWorkspaceIds, persist:Error?> buildingStream = rainierClient->/buildings;
    check assertBatchBuildings(buildingStream);

    foreach Workspace workspace in workspaces {
        _ = check rainierClient->/workspaces/[workspace.workspaceId].delete();
    }
    foreach Building building in buildings {
        _ = check rainierClient->/buildings/[building.buildingCode].delete();
    }
    check rainierClient.close();
}

@test:Config {
    groups: ["building", "mysql"]
}
function mysqlManyRelationBatchTest() returns error? {
    MySQLRainierClient rainierClient = check new ();
    Building[] buildings = batchBuildings();
    Workspace[] workspaces = batchWorkspaces();
    _ = check rainierClient->/buildings.post(buildings);
    _ = check rainierClient->/workspaces.post(workspaces);

    stream<BuildingWithWorkspaceIds, persist:Error?> buildingStream = rainierClient->/buildings;
    check assertBatchBuildings(buildingStream);

    foreach Workspace workspace in workspaces {
        _ = check rainierClient->/workspaces/[workspace.workspaceId].delete();
    }
    foreach Building building in buildings {
        _ = check rainierClient->/buildings/[building.buildingCode].delete();
    }
    check rainierClient.close();
}

@test:Config {
    groups: ["building", "mssql"]
}
function mssqlManyRelationBatchTest() returns error? {
    MSSQLRainierClient rainierClient = check new ();
    Building[] buildings = batchBuildings();
    Workspace[] workspaces = batchWorkspaces();
    _ = check rainierClient->/buildings.post(buildings);
    _ = check rainierClient->/workspaces.post(workspaces);

    stream<BuildingWithWorkspaceIds, persist:Error?> buildingStream = rainierClient->/buildings;
    check assertBatchBuildings(buildingStream);

    foreach Workspace workspace in workspaces {
        _ = check rainierClient->/workspaces/[workspace.workspaceId].delete();
    }
    foreach Building building in buildings {
        _ = check rainierClient->/buildings/[building.buildingCode].delete();
    }
    check rainierClient.close();
}

@test:Config {
    groups: ["building", "postgresql"]
}
function postgresqlManyRelationBatchTest() returns error? {
    PostgreSQLRainierClient rainierClient = check new ();
    Building[] buildings = batchBuildings();
    Workspace[] workspaces = batchWorkspaces();
    _ = check rainierClient->/buildings.post(buildings);
    _ = check rainierClient->/workspaces.post(workspaces);

    stream<BuildingWithWorkspaceIds, persist:Error?> buildingStream = rainierClient->/buildings;
    check assertBatchBuildings(buildingStream);

    foreach Workspace workspace in workspaces {
        _ = check rainierClient->/workspaces/[workspace.workspaceId].delete();
    }
    foreach Building building in buildings {
        _ = check rainierClient->/buildings/[building.buildingCode].delete();
    }
    check rainierClient.close();
}

// The database matches the building code without regard to case, so the workspace belongs to the building.
function linkCaseBuilding() returns Building => {
    buildingCode: "linkcase-1",
    city: "Colombo",
    state: "Western Province",
    country: "Sri Lanka",
    postalCode: "10370",
    'type: "rented"
};

function linkCaseWorkspace() returns Workspace => {
    workspaceId: "linkcase-workspace",
    workspaceType: "small",
    locationBuildingCode: "LINKCASE-1"
};

function assertLinkCaseBuilding(stream<BuildingWithWorkspaceIds, persist:Error?> buildingStream) returns error? {
    BuildingWithWorkspaceIds[] buildings = check from BuildingWithWorkspaceIds building in buildingStream
        where building.buildingCode == "linkcase-1"
        select building;
    test:assertEquals(buildings, [{buildingCode: "linkcase-1", workspaces: [{workspaceId: "linkcase-workspace"}]}]);
}

@test:Config {
    groups: ["building", "mysql"]
}
function mysqlManyRelationLinkCaseTest() returns error? {
    MySQLRainierClient rainierClient = check new ();
    _ = check rainierClient->/buildings.post([linkCaseBuilding()]);
    _ = check rainierClient->/workspaces.post([linkCaseWorkspace()]);

    stream<BuildingWithWorkspaceIds, persist:Error?> buildingStream = rainierClient->/buildings;
    check assertLinkCaseBuilding(buildingStream);

    _ = check rainierClient->/workspaces/[linkCaseWorkspace().workspaceId].delete();
    _ = check rainierClient->/buildings/[linkCaseBuilding().buildingCode].delete();
    check rainierClient.close();
}

@test:Config {
    groups: ["building", "mssql"]
}
function mssqlManyRelationLinkCaseTest() returns error? {
    MSSQLRainierClient rainierClient = check new ();
    _ = check rainierClient->/buildings.post([linkCaseBuilding()]);
    _ = check rainierClient->/workspaces.post([linkCaseWorkspace()]);

    stream<BuildingWithWorkspaceIds, persist:Error?> buildingStream = rainierClient->/buildings;
    check assertLinkCaseBuilding(buildingStream);

    _ = check rainierClient->/workspaces/[linkCaseWorkspace().workspaceId].delete();
    _ = check rainierClient->/buildings/[linkCaseBuilding().buildingCode].delete();
    check rainierClient.close();
}

// The building code holds the characters that end or escape an SQL string literal.
function linkQuoteBuilding() returns Building => {
    buildingCode: "O'Brien\\",
    city: "Colombo",
    state: "Western Province",
    country: "Sri Lanka",
    postalCode: "10370",
    'type: "rented"
};

function linkQuoteWorkspace() returns Workspace => {
    workspaceId: "linkquote-workspace",
    workspaceType: "small",
    locationBuildingCode: linkQuoteBuilding().buildingCode
};

function assertLinkQuoteBuilding(stream<BuildingWithWorkspaceIds, persist:Error?> buildingStream) returns error? {
    string code = linkQuoteBuilding().buildingCode;
    BuildingWithWorkspaceIds[] buildings = check from BuildingWithWorkspaceIds building in buildingStream
        where building.buildingCode == code
        select building;
    test:assertEquals(buildings, [{buildingCode: code, workspaces: [{workspaceId: "linkquote-workspace"}]}]);
}

@test:Config {
    groups: ["building", "h2"]
}
function h2ManyRelationLinkQuoteTest() returns error? {
    H2RainierClient rainierClient = check new ();
    _ = check rainierClient->/buildings.post([linkQuoteBuilding()]);
    _ = check rainierClient->/workspaces.post([linkQuoteWorkspace()]);

    stream<BuildingWithWorkspaceIds, persist:Error?> buildingStream = rainierClient->/buildings;
    error? result = assertLinkQuoteBuilding(buildingStream);

    _ = check rainierClient->/workspaces/[linkQuoteWorkspace().workspaceId].delete();
    _ = check rainierClient->/buildings/[linkQuoteBuilding().buildingCode].delete();
    check rainierClient.close();
    check result;
}

@test:Config {
    groups: ["building", "mysql"]
}
function mysqlManyRelationLinkQuoteTest() returns error? {
    MySQLRainierClient rainierClient = check new ();
    _ = check rainierClient->/buildings.post([linkQuoteBuilding()]);
    _ = check rainierClient->/workspaces.post([linkQuoteWorkspace()]);

    stream<BuildingWithWorkspaceIds, persist:Error?> buildingStream = rainierClient->/buildings;
    error? result = assertLinkQuoteBuilding(buildingStream);

    _ = check rainierClient->/workspaces/[linkQuoteWorkspace().workspaceId].delete();
    _ = check rainierClient->/buildings/[linkQuoteBuilding().buildingCode].delete();
    check rainierClient.close();
    check result;
}

@test:Config {
    groups: ["building", "mssql"]
}
function mssqlManyRelationLinkQuoteTest() returns error? {
    MSSQLRainierClient rainierClient = check new ();
    _ = check rainierClient->/buildings.post([linkQuoteBuilding()]);
    _ = check rainierClient->/workspaces.post([linkQuoteWorkspace()]);

    stream<BuildingWithWorkspaceIds, persist:Error?> buildingStream = rainierClient->/buildings;
    error? result = assertLinkQuoteBuilding(buildingStream);

    _ = check rainierClient->/workspaces/[linkQuoteWorkspace().workspaceId].delete();
    _ = check rainierClient->/buildings/[linkQuoteBuilding().buildingCode].delete();
    check rainierClient.close();
    check result;
}

@test:Config {
    groups: ["building", "postgresql"]
}
function postgresqlManyRelationLinkQuoteTest() returns error? {
    PostgreSQLRainierClient rainierClient = check new ();
    _ = check rainierClient->/buildings.post([linkQuoteBuilding()]);
    _ = check rainierClient->/workspaces.post([linkQuoteWorkspace()]);

    stream<BuildingWithWorkspaceIds, persist:Error?> buildingStream = rainierClient->/buildings;
    error? result = assertLinkQuoteBuilding(buildingStream);

    _ = check rainierClient->/workspaces/[linkQuoteWorkspace().workspaceId].delete();
    _ = check rainierClient->/buildings/[linkQuoteBuilding().buildingCode].delete();
    check rainierClient.close();
    check result;
}

// The related records of the second read cannot be read, so no row of that read is returned.
@test:Config {
    groups: ["building", "h2"],
    dependsOn: [h2ManyRelationBatchTest]
}
function h2ManyRelationBatchErrorTest() returns error? {
    H2RainierClient rainierClient = check new ();
    Building[] buildings = batchBuildings();
    Workspace[] workspaces = batchWorkspaces();
    _ = check rainierClient->/buildings.post(buildings);
    _ = check rainierClient->/workspaces.post(workspaces);

    stream<BuildingWithWorkspaceIds, persist:Error?> buildingStream = rainierClient->/buildings;
    foreach int i in 0 ..< manyRelationReadAhead {
        record {|BuildingWithWorkspaceIds value;|}? next = check buildingStream.next();
        test:assertTrue(next is record {|BuildingWithWorkspaceIds value;|});
    }
    _ = check rainierClient->executeNativeSQL(`ALTER TABLE "Workspace" RENAME TO "WorkspaceHidden"`);
    record {|BuildingWithWorkspaceIds value;|}|persist:Error? first = buildingStream.next();
    record {|BuildingWithWorkspaceIds value;|}|persist:Error? second = buildingStream.next();
    _ = check rainierClient->executeNativeSQL(`ALTER TABLE "WorkspaceHidden" RENAME TO "Workspace"`);
    check buildingStream.close();
    if first !is persist:Error || second !is persist:Error {
        test:assertFail("Expected the read of the related records to fail");
    }
    test:assertEquals(second.message(), first.message());

    foreach Workspace workspace in workspaces {
        _ = check rainierClient->/workspaces/[workspace.workspaceId].delete();
    }
    foreach Building building in buildings {
        _ = check rainierClient->/buildings/[building.buildingCode].delete();
    }
    check rainierClient.close();
}
