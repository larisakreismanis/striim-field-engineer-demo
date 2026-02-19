UPDATE dbo.Products
SET Price = Price + 1.00
WHERE ProductID = 1;

Select *
from dbo.Products
where ProductID = 1;