USE RetailDemo;
GO

SELECT TOP (20)
    __$operation,
    productid,
    price,
    __$start_lsn,
    __$seqval
FROM cdc.dbo_Products_CT
ORDER BY __$start_lsn DESC, __$seqval DESC;
