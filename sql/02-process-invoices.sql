-- Re-running this synthetic batch must not create duplicate invoices.
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF DB_NAME() <> N'OmsLab' THROW 51000, 'Select the OmsLab database first.', 1;
BEGIN TRANSACTION;
INSERT dbo.Invoices(InvoiceId, OrderId, Amount)
SELECT o.OrderId, o.OrderId, o.Amount
FROM dbo.Orders AS o
WHERE NOT EXISTS (
    SELECT 1 FROM dbo.Invoices AS i WITH (UPDLOCK, HOLDLOCK) WHERE i.OrderId = o.OrderId
);
UPDATE o SET Status = 'Invoiced'
FROM dbo.Orders AS o INNER JOIN dbo.Invoices AS i ON i.OrderId = o.OrderId;
COMMIT;
