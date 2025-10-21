-- Test script to verify AdventureWorks database restoration
USE master;

-- List all databases
PRINT 'Available databases:'
SELECT name as DatabaseName, database_id, create_date 
FROM sys.databases 
ORDER BY name;

-- If AdventureWorks exists, show some sample data
IF EXISTS (SELECT name FROM sys.databases WHERE name = 'AdventureWorks')
BEGIN
    PRINT 'AdventureWorks database found! Checking contents...'
    USE AdventureWorks;
    
    -- Show table count
    PRINT 'Table count:'
    SELECT COUNT(*) as TableCount 
    FROM INFORMATION_SCHEMA.TABLES 
    WHERE TABLE_TYPE = 'BASE TABLE';
    
    -- Show sample customer data (if SalesLT schema exists)
    IF EXISTS (SELECT * FROM INFORMATION_SCHEMA.SCHEMATA WHERE SCHEMA_NAME = 'SalesLT')
    BEGIN
        PRINT 'Sample customer data:'
        SELECT TOP 5 
            CustomerID, 
            FirstName, 
            LastName, 
            CompanyName
        FROM SalesLT.Customer;
    END
    ELSE
    BEGIN
        PRINT 'SalesLT schema not found in AdventureWorks database'
    END
END
ELSE
BEGIN
    PRINT 'ERROR: AdventureWorks database not found!'
END