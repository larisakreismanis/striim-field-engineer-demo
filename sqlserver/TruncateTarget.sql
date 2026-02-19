-- TargetTruncate.sql (Postgres target)
-- Clears tables for reruns of Initial Load

BEGIN;

    TRUNCATE TABLE
  dbo.payments
    ,
  dbo.orderitems,
  dbo.orders,
  dbo.products,
  dbo.customers
RESTART IDENTITY
CASCADE;

COMMIT;
