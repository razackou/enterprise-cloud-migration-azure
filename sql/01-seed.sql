-- Execute only against a newly created, empty OmsLab database on the VMware VM.
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF DB_NAME() <> N'OmsLab' THROW 51000, 'Select the OmsLab database first.', 1;
IF EXISTS (SELECT 1 FROM sys.tables WHERE is_ms_shipped = 0)
    THROW 51001, 'Refusing to seed a database containing user tables.', 1;

BEGIN TRANSACTION;
CREATE TABLE dbo.Customers (
    CustomerId int NOT NULL CONSTRAINT PK_Customers PRIMARY KEY,
    Name nvarchar(80) NOT NULL
);
CREATE TABLE dbo.Orders (
    OrderId int NOT NULL CONSTRAINT PK_Orders PRIMARY KEY,
    CustomerId int NOT NULL CONSTRAINT FK_Orders_Customers REFERENCES dbo.Customers(CustomerId),
    Amount decimal(12,2) NOT NULL CONSTRAINT CK_Orders_Amount CHECK (Amount > 0),
    Status varchar(20) NOT NULL
);
CREATE TABLE dbo.Invoices (
    InvoiceId int NOT NULL CONSTRAINT PK_Invoices PRIMARY KEY,
    OrderId int NOT NULL CONSTRAINT UQ_Invoices_Order UNIQUE,
    Amount decimal(12,2) NOT NULL,
    CONSTRAINT FK_Invoices_Orders FOREIGN KEY (OrderId) REFERENCES dbo.Orders(OrderId)
);

;WITH numbers AS (
    SELECT 1 AS n UNION ALL SELECT n + 1 FROM numbers WHERE n < 100
)
INSERT dbo.Customers(CustomerId, Name)
SELECT n, CONCAT(N'Synthetic Customer ', n) FROM numbers OPTION (MAXRECURSION 100);

;WITH numbers AS (
    SELECT 1 AS n UNION ALL SELECT n + 1 FROM numbers WHERE n < 1000
)
INSERT dbo.Orders(OrderId, CustomerId, Amount, Status)
SELECT n, ((n - 1) % 100) + 1, CAST(10 + n * 0.25 AS decimal(12,2)), 'Pending'
FROM numbers OPTION (MAXRECURSION 1000);
COMMIT;
