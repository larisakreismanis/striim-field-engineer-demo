-- CDCSetup.sql
-- Enables SQL Server CDC on RetailDemo + the retail tables

USE RetailDemo;
GO

-- Enable CDC at the database level (safe re-run)
IF EXISTS (SELECT 1
FROM sys.databases
WHERE name = N'RetailDemo' AND is_cdc_enabled = 0)
BEGIN
  EXEC sys.sp_cdc_enable_db;
END
GO

-- Enable CDC per table (safe re-run)
DECLARE @schema sysname = N'dbo';

DECLARE @tables TABLE (TableName sysname);
INSERT INTO @tables
  (TableName)
VALUES
  (N'Customers'),
  (N'Products'),
  (N'Orders'),
  (N'OrderItems'),
  (N'Payments');

DECLARE @t sysname;

DECLARE table_cursor CURSOR LOCAL FAST_FORWARD FOR
SELECT TableName
FROM @tables;

OPEN table_cursor;
FETCH NEXT FROM table_cursor INTO @t;

WHILE @@FETCH_STATUS = 0
BEGIN
  IF EXISTS (
        SELECT 1
  FROM sys.tables
  WHERE name = @t
    AND schema_id = SCHEMA_ID(@schema)
    AND is_tracked_by_cdc = 0
    )
    BEGIN
    EXEC sys.sp_cdc_enable_table
            @source_schema = @schema,
            @source_name   = @t,
            @role_name     = NULL;
  END

  FETCH NEXT FROM table_cursor INTO @t;
END

CLOSE table_cursor;
DEALLOCATE table_cursor;
GO

-- Optional: confirm SQL Agent CDC jobs exist (capture + cleanup)
-- (Useful when narrating what CDC is doing)
SELECT name
FROM msdb.dbo.sysjobs
WHERE name LIKE 'cdc.%RetailDemo%';
GO
