-- Benchmark table: 33 columns, mixed types, clustered int PK, ~1M rows
-- Data is synthetically generated with similar profile to production workload

USE master;
GO

IF EXISTS (SELECT * FROM sys.databases WHERE name = 'BenchDB')
    DROP DATABASE BenchDB;
GO

CREATE DATABASE BenchDB;
GO

USE BenchDB;
GO

CREATE TABLE dbo.PRODUCT_CATALOG (
    ProductID   INT NOT NULL,
    RegionID INT NOT NULL,
    ProductName NVARCHAR(500) NULL,
    ShortDescription NVARCHAR(2000) NULL,
    LongDescription NVARCHAR(4000) NULL,
    SKU NVARCHAR(100) NULL,
    Manufacturer NVARCHAR(200) NULL,
    Brand NVARCHAR(100) NULL,
    CategoryPath NVARCHAR(500) NULL,
    TagList NVARCHAR(1000) NULL,
    UnitPrice FLOAT NULL,
    Weight REAL NULL,
    StockQty INT NULL,
    MinOrderQty SMALLINT NULL,
    LeadTimeDays TINYINT NULL,
    IsAvailable BIT NULL,
    IsHazardous BIT NULL,
    IsFeatured BIT NULL,
    Rating FLOAT NULL,
    ReviewCount INT NULL,
    ViewCount BIGINT NULL,
    Checksum INT NULL,
    OriginCountry NVARCHAR(50) NULL,
    ComplianceCode NVARCHAR(100) NULL,
    InternalNotes NVARCHAR(1000) NULL,
    CreatedBy NVARCHAR(100) NULL,
    CreatedAt DATETIME NULL,
    ModifiedBy NVARCHAR(100) NULL,
    ModifiedAt DATETIME NULL,
    PublishedBy NVARCHAR(100) NULL,
    PublishedAt DATETIME NULL,
    ArchivedAt DATETIME NULL,
    ExpiresAt DATETIME NULL,

    CONSTRAINT PK_PRODUCT_CATALOG PRIMARY KEY CLUSTERED (ProductID, RegionID)
);
GO

CREATE NONCLUSTERED INDEX IDX_Checksum ON dbo.PRODUCT_CATALOG (Checksum);
GO

-- Seed ~1M rows: 200k products x 5 regions
-- Sparse ProductID (gaps via multiplier) to mimic real-world sequences
;WITH Nums AS (
    SELECT TOP 200000 ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) * 7 + 1000 AS pid
    FROM sys.all_objects a CROSS JOIN sys.all_objects b
)
INSERT INTO dbo.PRODUCT_CATALOG
SELECT
    pid,
    r.rid,
    CONCAT(N'Product ', pid, N'-', r.rid, N' ', LEFT(NEWID(), 8)),
    CONCAT(N'Short desc ', pid, N'. ', REPLICATE(N'Sample text. ', ABS(CHECKSUM(NEWID())) % 4 + 1)),
    CASE WHEN ABS(CHECKSUM(NEWID())) % 3 > 0
        THEN CONCAT(N'Detailed description ', pid, N'. ', REPLICATE(N'Content block. ', ABS(CHECKSUM(NEWID())) % 8 + 1))
        ELSE NULL END,
    CONCAT(N'SKU-', pid, N'-', r.rid),
    CASE ABS(CHECKSUM(NEWID())) % 6
        WHEN 0 THEN N'Acme Corp' WHEN 1 THEN N'GlobalTech'
        WHEN 2 THEN N'NovaChem' WHEN 3 THEN N'PrimeMfg'
        WHEN 4 THEN N'EuroWorks' ELSE N'AsiaSource' END,
    CASE ABS(CHECKSUM(NEWID())) % 5
        WHEN 0 THEN N'ProLine' WHEN 1 THEN N'EcoSeries'
        WHEN 2 THEN N'MaxDuty' WHEN 3 THEN N'QuickFit' ELSE N'CoreBasic' END,
    CONCAT(N'Root/', CASE ABS(CHECKSUM(NEWID())) % 4
        WHEN 0 THEN N'Electronics' WHEN 1 THEN N'Chemicals'
        WHEN 2 THEN N'Mechanical' ELSE N'Consumables' END,
        N'/', CASE ABS(CHECKSUM(NEWID())) % 3
        WHEN 0 THEN N'TypeA' WHEN 1 THEN N'TypeB' ELSE N'TypeC' END),
    CASE WHEN ABS(CHECKSUM(NEWID())) % 4 > 0
        THEN CONCAT(N'tag1,tag2,tag', ABS(CHECKSUM(NEWID())) % 20) ELSE NULL END,
    ROUND(CAST(ABS(CHECKSUM(NEWID())) % 100000 AS FLOAT) / 100.0, 2),
    ROUND(CAST(ABS(CHECKSUM(NEWID())) % 50000 AS FLOAT) / 1000.0, 3),
    ABS(CHECKSUM(NEWID())) % 10000,
    CAST(ABS(CHECKSUM(NEWID())) % 100 + 1 AS SMALLINT),
    CAST(ABS(CHECKSUM(NEWID())) % 90 + 1 AS TINYINT),
    CASE WHEN ABS(CHECKSUM(NEWID())) % 10 > 1 THEN 1 ELSE 0 END,
    CASE WHEN ABS(CHECKSUM(NEWID())) % 20 = 0 THEN 1 ELSE 0 END,
    CASE WHEN ABS(CHECKSUM(NEWID())) % 8 = 0 THEN 1 ELSE 0 END,
    ROUND(CAST(ABS(CHECKSUM(NEWID())) % 50 AS FLOAT) / 10.0, 1),
    ABS(CHECKSUM(NEWID())) % 5000,
    CAST(ABS(CHECKSUM(NEWID())) % 1000000 AS BIGINT) + 1000,
    ABS(CHECKSUM(NEWID())),
    CASE ABS(CHECKSUM(NEWID())) % 8
        WHEN 0 THEN N'US' WHEN 1 THEN N'DE' WHEN 2 THEN N'CN'
        WHEN 3 THEN N'JP' WHEN 4 THEN N'FR' WHEN 5 THEN N'BR'
        WHEN 6 THEN N'IN' ELSE N'KR' END,
    CASE WHEN ABS(CHECKSUM(NEWID())) % 3 = 0
        THEN CONCAT(N'COMP-', ABS(CHECKSUM(NEWID())) % 9999) ELSE NULL END,
    CASE WHEN ABS(CHECKSUM(NEWID())) % 6 = 0 THEN N'Internal review pending' ELSE NULL END,
    CONCAT(N'admin', ABS(CHECKSUM(NEWID())) % 30),
    DATEADD(DAY, -(ABS(CHECKSUM(NEWID())) % 1800), GETDATE()),
    CONCAT(N'editor', ABS(CHECKSUM(NEWID())) % 30),
    DATEADD(DAY, -(ABS(CHECKSUM(NEWID())) % 400), GETDATE()),
    CASE WHEN ABS(CHECKSUM(NEWID())) % 2 = 0
        THEN CONCAT(N'pub', ABS(CHECKSUM(NEWID())) % 10) ELSE NULL END,
    CASE WHEN ABS(CHECKSUM(NEWID())) % 2 = 0
        THEN DATEADD(DAY, -(ABS(CHECKSUM(NEWID())) % 300), GETDATE()) ELSE NULL END,
    CASE WHEN ABS(CHECKSUM(NEWID())) % 10 = 0
        THEN DATEADD(DAY, -(ABS(CHECKSUM(NEWID())) % 100), GETDATE()) ELSE NULL END,
    CASE WHEN ABS(CHECKSUM(NEWID())) % 8 = 0
        THEN DATEADD(DAY, ABS(CHECKSUM(NEWID())) % 365, GETDATE()) ELSE NULL END
FROM Nums n
CROSS JOIN (SELECT 1 AS rid UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4 UNION ALL SELECT 5) r;
GO

SELECT COUNT(*) AS total_rows FROM dbo.PRODUCT_CATALOG;
GO

PRINT 'BenchDB ready: PRODUCT_CATALOG ~1M rows, 33 columns, clustered PK (ProductID, RegionID)';
GO