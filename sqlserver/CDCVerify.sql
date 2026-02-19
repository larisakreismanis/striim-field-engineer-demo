-- CDCVerify.sql
-- Verifies CDC is enabled and that changes are being captured

USE RetailDemo;
GO

-- 1) Database-level CDC
SELECT name AS DatabaseName, is_cdc_enabled
FROM sys.databases
WHERE name = N'RetailDemo';
GO

-- 2) Table-level CDC (only user tables)
SELECT t.name AS TableName, t.is_tracked_by_cdc
FROM sys.tables t
WHERE t.is_ms_shipped = 0
ORDER BY t.name;
GO

-- 3) Show which tables CDC created capture instances for
SELECT
    ct.capture_instance,
    ct.source_object_id,
    OBJECT_SCHEMA_NAME(ct.source_object_id) AS source_schema,
    OBJECT_NAME(ct.source_object_id) AS source_table
FROM cdc.change_tables ct
ORDER BY source_schema, source_table;
GO

-- 4) Smoke test: generate 1 CDC change + read it back
INSERT INTO dbo.Products
    (ProductName, Price)
VALUES
    (N'TestCDCProduct', 99.99);
GO

-- Note: this returns change rows for Products
SELECT TOP (50)
    *
FROM cdc.dbo_Products_CT
ORDER BY __$start_lsn DESC, __$seqval DESC;
GO
