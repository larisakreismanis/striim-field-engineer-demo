-- CreateSampleData.sql
-- Creates sample data for tables
USE RetailDemo;
GO

SET NOCOUNT ON;

-- Reset tables (safe re-run support)
DELETE FROM dbo.Payments;
DELETE FROM dbo.OrderItems;
DELETE FROM dbo.Orders;
DELETE FROM dbo.Products;
DELETE FROM dbo.Customers;
GO

-- Customers (2,000)
;WITH
    n
    AS
    (
        SELECT TOP (2000)
            ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i
        FROM sys.all_objects a
    CROSS JOIN sys.all_objects b
    )
INSERT INTO dbo.Customers
    (FirstName, LastName, Email, CreatedAt)
SELECT
    CONCAT('First', i),
    CONCAT('Last', i),
    CONCAT('customer', i, '@example.com'),
    DATEADD(DAY, -ABS(CHECKSUM(NEWID())) % 365, GETDATE())
FROM n;
GO

-- Products (250)
;WITH
    n
    AS
    (
        SELECT TOP (250)
            ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i
        FROM sys.all_objects
    )
INSERT INTO dbo.Products
    (ProductName, Price, CreatedAt)
SELECT
    CONCAT('Product ', i),
    CAST((ABS(CHECKSUM(NEWID())) % 50000) / 100.0 + 1.00 AS DECIMAL(10,2)),
    DATEADD(DAY, -ABS(CHECKSUM(NEWID())) % 365, GETDATE())
FROM n;
GO

-- Orders (5,000)
;WITH
    n
    AS
    (
        SELECT TOP (5000)
            ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i
        FROM sys.all_objects a
    CROSS JOIN sys.all_objects b
    )
INSERT INTO dbo.Orders
    (CustomerID, OrderDate, Status)
SELECT
    1 + (ABS(CHECKSUM(NEWID())) % 2000),
    DATEADD(MINUTE, -ABS(CHECKSUM(NEWID())) % 200000, GETDATE()),
    CHOOSE(1 + (ABS(CHECKSUM(NEWID())) % 5),
         'PLACED','PAID','SHIPPED','DELIVERED','CANCELLED')
FROM n;
GO

-- OrderItems (15,000)
;WITH
    n
    AS
    (
        SELECT TOP (15000)
            ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i
        FROM sys.all_objects a
    CROSS JOIN sys.all_objects b
    )
INSERT INTO dbo.OrderItems
    (OrderID, ProductID, Quantity)
SELECT
    1 + (ABS(CHECKSUM(NEWID())) % 5000),
    1 + (ABS(CHECKSUM(NEWID())) % 250),
    1 + (ABS(CHECKSUM(NEWID())) % 5)
FROM n;
GO

-- Payments (from Orders and Items tables)
INSERT INTO dbo.Payments
    (OrderID, Amount, PaymentDate)
SELECT
    o.OrderID,
    CAST(SUM(oi.Quantity * p.Price) AS DECIMAL(10,2)) AS Amount,
    DATEADD(MINUTE, 5, o.OrderDate)
FROM dbo.Orders o
    JOIN dbo.OrderItems oi ON oi.OrderID = o.OrderID
    JOIN dbo.Products p ON p.ProductID = oi.ProductID
WHERE o.Status <> 'CANCELLED'
GROUP BY o.OrderID, o.OrderDate;
GO
