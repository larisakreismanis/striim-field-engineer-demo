-- CreateSampleData.sql
-- Demo-proof seeding for RetailDemo (SQL Server)
-- Goals:
-- 1) Safe re-run (clears tables in FK order)
-- 2) No ABS(INT_MIN) overflow (use BIGINT before ABS)
-- 3) OrderItems samples real OrderIDs and ProductIDs (no guessing identity ranges)
-- 4) Optional CDC demo transactions at bottom (commented out)

USE RetailDemo;
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

-------------------------------------------------------------------------------
-- Reset tables (FK-safe order)
-------------------------------------------------------------------------------
BEGIN TRY
    BEGIN TRAN;

    -- Child -> parent deletes avoid FK violations.
    DELETE FROM dbo.Payments;
    DELETE FROM dbo.OrderItems;
    DELETE FROM dbo.Orders;
    DELETE FROM dbo.Products;
    DELETE FROM dbo.Customers;

    COMMIT;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    THROW;
END CATCH;
GO

-------------------------------------------------------------------------------
-- Customers (2,000)
-------------------------------------------------------------------------------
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
    DATEADD(DAY, -(ABS(CAST(CHECKSUM(NEWID()) AS BIGINT)) % 365), GETDATE())
FROM n;
GO

-------------------------------------------------------------------------------
-- Products (250)
-------------------------------------------------------------------------------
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
    CAST(((ABS(CAST(CHECKSUM(NEWID()) AS BIGINT)) % 50000) / 100.0) + 1.00 AS DECIMAL(10,2)),
    DATEADD(DAY, -(ABS(CAST(CHECKSUM(NEWID()) AS BIGINT)) % 365), GETDATE())
FROM n;
GO

-------------------------------------------------------------------------------
-- Orders (5,000)
-------------------------------------------------------------------------------
-- Orders (5,000) - deterministic-safe version
;WITH
    n
    AS
    (
        SELECT TOP (5000)
            ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i
        FROM sys.all_objects a
    CROSS JOIN sys.all_objects b
    ),
    Randomized
    AS
    (
        SELECT
            i,
            ABS(CAST(CHECKSUM(NEWID()) AS BIGINT)) AS r
        FROM n
    )
INSERT INTO dbo.Orders
    (CustomerID, OrderDate, [Status])
SELECT
    1 + (r % (SELECT COUNT(*)
    FROM dbo.Customers)),
    DATEADD(MINUTE, -(r % 200000), GETDATE()),
    CASE (r % 5)
        WHEN 0 THEN 'PLACED'
        WHEN 1 THEN 'PAID'
        WHEN 2 THEN 'SHIPPED'
        WHEN 3 THEN 'DELIVERED'
        ELSE 'CANCELLED'
    END
FROM Randomized;
GO

-------------------------------------------------------------------------------
-- OrderItems (15,000) [samples real Orders + Products, no identity assumptions]
-------------------------------------------------------------------------------
;WITH
    n
    AS
    (
        SELECT TOP (15000)
            ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i
        FROM sys.all_objects a
    CROSS JOIN sys.all_objects b
    ),
    o
    AS
    (
        SELECT
            OrderID,
            ROW_NUMBER() OVER (ORDER BY OrderID) AS rn
        FROM dbo.Orders
    ),
    p
    AS
    (
        SELECT
            ProductID,
            ROW_NUMBER() OVER (ORDER BY ProductID) AS rn
        FROM dbo.Products
    ),
    counts
    AS
    (
        SELECT
            (SELECT COUNT(*)
            FROM o) AS OrderCount,
            (SELECT COUNT(*)
            FROM p) AS ProductCount
    )
INSERT INTO dbo.OrderItems
    (OrderID, ProductID, Quantity)
SELECT
    o.OrderID,
    p.ProductID,
    1 + (ABS(CAST(CHECKSUM(NEWID()) AS BIGINT)) % 5) AS Quantity
FROM n
CROSS JOIN counts c
    JOIN o ON o.rn = 1 + (ABS(CAST(CHECKSUM(NEWID()) AS BIGINT)) % c.OrderCount)
    JOIN p ON p.rn = 1 + (ABS(CAST(CHECKSUM(NEWID()) AS BIGINT)) % c.ProductCount);
GO

-------------------------------------------------------------------------------
-- Payments (computed from Orders + OrderItems + Products)
-------------------------------------------------------------------------------
INSERT INTO dbo.Payments
    (OrderID, Amount, PaymentDate)
SELECT
    o.OrderID,
    CAST(SUM(oi.Quantity * p.Price) AS DECIMAL(10,2)) AS Amount,
    DATEADD(MINUTE, 5, o.OrderDate)
FROM dbo.Orders o
    JOIN dbo.OrderItems oi ON oi.OrderID = o.OrderID
    JOIN dbo.Products p ON p.ProductID = oi.ProductID
WHERE o.[Status] <> 'CANCELLED'
GROUP BY o.OrderID, o.OrderDate;
GO

-------------------------------------------------------------------------------
-- Sanity checks (fast)
-------------------------------------------------------------------------------
SELECT
    (SELECT COUNT(*)
    FROM dbo.Customers)  AS Customers,
    (SELECT COUNT(*)
    FROM dbo.Products)   AS Products,
    (SELECT COUNT(*)
    FROM dbo.Orders)     AS Orders,
    (SELECT COUNT(*)
    FROM dbo.OrderItems) AS OrderItems,
    (SELECT COUNT(*)
    FROM dbo.Payments)   AS Payments,
    (SELECT COUNT(*)
    FROM dbo.Orders
    WHERE [Status] IS NULL) AS NullStatuses;
GO

-- FK integrity check (should be 0, 0)
SELECT
    SUM(CASE WHEN o.OrderID IS NULL THEN 1 ELSE 0 END) AS BadOrderItems_Order,
    SUM(CASE WHEN p.ProductID IS NULL THEN 1 ELSE 0 END) AS BadOrderItems_Product
FROM dbo.OrderItems oi
    LEFT JOIN dbo.Orders o ON o.OrderID = oi.OrderID
    LEFT JOIN dbo.Products p ON p.ProductID = oi.ProductID;
GO

-------------------------------------------------------------------------------
-- OPTIONAL: CDC demo transactions (uncomment to run live during demo)
-- These create obvious INSERT/UPDATE events for your CDC app.
-------------------------------------------------------------------------------
/*
-- 1) Insert a new order + items
DECLARE @CustomerID INT = (SELECT TOP 1 CustomerID FROM dbo.Customers ORDER BY CHECKSUM(NEWID()));
INSERT dbo.Orders (CustomerID, OrderDate, [Status])
VALUES (@CustomerID, GETDATE(), 'PLACED');

DECLARE @NewOrderID INT = SCOPE_IDENTITY();

DECLARE @P1 INT = (SELECT TOP 1 ProductID FROM dbo.Products ORDER BY CHECKSUM(NEWID()));
DECLARE @P2 INT = (SELECT TOP 1 ProductID FROM dbo.Products WHERE ProductID <> @P1 ORDER BY CHECKSUM(NEWID()));

INSERT dbo.OrderItems (OrderID, ProductID, Quantity)
VALUES (@NewOrderID, @P1, 2), (@NewOrderID, @P2, 1);

-- 2) Update status (simple, visible)
UPDATE dbo.Orders
SET [Status] = 'SHIPPED'
WHERE OrderID = @NewOrderID;

-- 3) Update a product price (another table change)
UPDATE dbo.Products
SET Price = Price + 1.00
WHERE ProductID = @P1;

-- 4) (Optional) Recompute payment for that order
DELETE FROM dbo.Payments WHERE OrderID = @NewOrderID;

INSERT dbo.Payments (OrderID, Amount, PaymentDate)
SELECT
    o.OrderID,
    CAST(SUM(oi.Quantity * p.Price) AS DECIMAL(10,2)) AS Amount,
    DATEADD(MINUTE, 5, o.OrderDate)
FROM dbo.Orders o
JOIN dbo.OrderItems oi ON oi.OrderID = o.OrderID
JOIN dbo.Products p ON p.ProductID = oi.ProductID
WHERE o.OrderID = @NewOrderID
GROUP BY o.OrderID, o.OrderDate;
*/
