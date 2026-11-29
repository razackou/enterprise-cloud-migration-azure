-- Full synthetic row comparison: more discriminating than row counts/totals.
SET NOCOUNT ON;
SELECT (
    SELECT 1 AS schema_version,
      JSON_QUERY((SELECT CustomerId, Name FROM dbo.Customers ORDER BY CustomerId FOR JSON PATH)) AS customers,
      JSON_QUERY((SELECT OrderId, CustomerId, CONVERT(varchar(40), Amount) AS Amount, Status
                  FROM dbo.Orders ORDER BY OrderId FOR JSON PATH)) AS orders,
      JSON_QUERY((SELECT InvoiceId, OrderId, CONVERT(varchar(40), Amount) AS Amount
                  FROM dbo.Invoices ORDER BY InvoiceId FOR JSON PATH)) AS invoices
    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
) AS SnapshotJson;
