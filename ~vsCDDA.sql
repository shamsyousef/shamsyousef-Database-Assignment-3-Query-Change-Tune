SELECT TOP 5 * FROM finance.Invoices
-- ==========================================
-- Task 1: The Finance Meeting (1.1, 1.2, 1.3)


-- 1.1 & 1.2: Create session-only working list with overdue invoices & priority
DROP TABLE IF EXISTS #LateInvoices;

SELECT
    InvoiceNumber,
    StudentId,
    TotalAmount,
    PaidAmount,
    (TotalAmount - PaidAmount) AS RemainingAmount,
    DATEDIFF(DAY, DueAtUtc, SYSUTCDATETIME()) AS DaysLate,
    CASE
        WHEN DATEDIFF(DAY, DueAtUtc, SYSUTCDATETIME()) > 60
             OR (TotalAmount - PaidAmount) > 10000 THEN N'Urgent'
        WHEN DATEDIFF(DAY, DueAtUtc, SYSUTCDATETIME()) > 30 THEN N'Medium'
        ELSE N'Low'
    END AS Priority
INTO #LateInvoices
FROM finance.Invoices
WHERE DueAtUtc < SYSUTCDATETIME()
  AND PaidAmount < TotalAmount;

-- 1.3: Show urgent first, and largest remaining amounts at the top of each group
SELECT
    InvoiceNumber,
    StudentId,
    TotalAmount,
    PaidAmount,
    RemainingAmount,
    DaysLate,
    Priority
FROM #LateInvoices
ORDER BY
    CASE Priority
        WHEN N'Urgent' THEN 1
        WHEN N'Medium' THEN 2
        ELSE 3
    END,
    RemainingAmount DESC;
-- ==========================================
-- Task 2: A New Department (2.1 & 2.2)

-- 2.1: New department Data Science & Artificial Intelligence (DSAI)
INSERT INTO academic.Departments (Code, Name, Description, IsActive, CreatedAtUtc, IsDeleted)
VALUES (
    N'DSAI',
    N'Data Science & Artificial Intelligence',
    N'Department covering data analysis, machine learning, and artificial intelligence.',
    1,
    SYSUTCDATETIME(),
    0
);

-- 2.2: First course Introduction to Data Analysis (DSAI-101)
DECLARE @DsaiDeptId INT = (SELECT Id FROM academic.Departments WHERE Code = N'DSAI');

INSERT INTO academic.Courses (DepartmentId, Code, Title, Description, CreditHours, PassingScore, IsActive, CreatedAtUtc, Price)
VALUES (
    @DsaiDeptId,
    N'DSAI-101',
    N'Introduction to Data Analysis',
    N'Foundational course in data analysis and visualization.',
    3.00,
    60.00,
    1,
    SYSUTCDATETIME(),
    1250.00
);

INSERT INTO delivery.AcademicTerms (
    AcademicYear,
    TermCode,
    Name,
    StartDate,
    EndDate,
    RegistrationStartDate,
    RegistrationEndDate,
    Status
)
VALUES (
    2027,
    N'SUMMER',
    N'Summer 2027',
    '2027-06-15',
    '2027-08-31',
    '2027-05-01',
    '2027-06-10',
    1
);

-- 2.4: Announcement to all students 
INSERT INTO communication.Announcements (
    SectionId,
    Title,
    Body,
    PublishedAtUtc,
    ExpiresAtUtc,
    CreatedByUserId,
    CreatedAtUtc,
    UpdatedAtUtc,
    Status
)
VALUES (
    NULL,
    N'Summer 2027 Registration Opens on 1 May',
    N'Registration for the Summer 2027 term opens on 1 May 2027 and closes on 10 June 2027.',
    SYSUTCDATETIME(),
    '2027-06-10 23:59:59',
    1,
    SYSUTCDATETIME(),
    SYSUTCDATETIME(),
    2
);

-- 2.5: New role for Teaching Assistants
INSERT INTO [identity].Roles (Code, Name, Description, IsSystem, IsDeleted)
VALUES (
    N'TEACHING_ASSISTANT',
    N'Teaching Assistant',
    N'Assists instructors with labs, grading, and student support.',
    0,
    0
);

-- ==========================================
-- Task 3: Invoice Numbers (3.1, 3.2, 3.3)
-- ==========================================

-- 3.1: Create a standalone Sequence for invoice numbering


CREATE SEQUENCE finance.LabInvoiceSeq
    AS BIGINT
    START WITH 1
    INCREMENT BY 1;
GO

-- 3.2: Create one new invoice (4,500 EGP, due in 30 days, nothing paid yet)
DECLARE @NextNum BIGINT = NEXT VALUE FOR finance.LabInvoiceSeq;
DECLARE @InvoiceNo NVARCHAR(50) = CONCAT(
    N'LAB-INV-',
    YEAR(SYSUTCDATETIME()),
    N'-',
    RIGHT(CONCAT(N'000000', @NextNum), 6)
);

INSERT INTO finance.Invoices (
    InvoiceNumber,
    StudentId,
    TermId,
    CurrencyCode,
    IssuedAtUtc,
    DueAtUtc,
    TotalAmount,
    PaidAmount,
    CreatedAtUtc,
    Status
)
VALUES (
    @InvoiceNo,
    1,
    5,
    N'EGP',
    SYSUTCDATETIME(),
    DATEADD(DAY, 30, SYSUTCDATETIME()),
    4500.00,
    0.00,
    SYSUTCDATETIME(),
    1
);

-- Verify the inserted invoice
SELECT TOP (1) *
FROM finance.Invoices
ORDER BY Id DESC;
GO

-- 3.3: Take a number inside a transaction, then ROLLBACK, and check the next number
BEGIN TRANSACTION;
    SELECT NEXT VALUE FOR finance.LabInvoiceSeq AS NumberTakenInsideTransaction;
ROLLBACK TRANSACTION;

-- Even after ROLLBACK, the sequence does NOT roll back (creates a gap)
SELECT NEXT VALUE FOR finance.LabInvoiceSeq AS NextNumberAfterRollback;
GO
-- ==========================================
-- Task 4: Next Summer's Timetable
-- ==========================================

DECLARE @Summer2027TermId INT = (
    SELECT TOP (1) Id
    FROM delivery.AcademicTerms
    WHERE Name = N'Summer 2027'
    ORDER BY Id DESC
);

DECLARE @MostRecentTermId INT = (
    SELECT TOP (1) Id
    FROM delivery.AcademicTerms
    WHERE Id <> @Summer2027TermId
      AND Id IN (SELECT DISTINCT TermId FROM delivery.Sections)
    ORDER BY StartDate DESC
);

-- Copy all sections from the most recent term into Summer 2027 at once
INSERT INTO delivery.Sections (
    CourseId,
    TermId,
    SectionCode,
    Capacity,
    Location,
    CreatedAtUtc,
    DeliveryMode,
    Status
)
SELECT
    CourseId,
    @Summer2027TermId,
    SectionCode,
    Capacity,
    Location,
    SYSUTCDATETIME(),
    DeliveryMode,
    Status
FROM delivery.Sections
WHERE TermId = @MostRecentTermId;

-- Show the new sections for Summer 2027
SELECT *
FROM delivery.Sections
WHERE TermId = @Summer2027TermId;
GO
-- Task 5: Management Reports (5.1 - 5.24)
-- ==========================================

-- 5.1: Course catalog with readable headers, heaviest first, then alphabetical
SELECT
    Code        AS [Course Code],
    Title       AS [Course Title],
    CreditHours AS [Credit Hours]
FROM academic.Courses
ORDER BY CreditHours DESC, Title ASC;
GO
-- 5.2: 5 random students (different 5 every time)
SELECT TOP (5)
    Id,
    UserId,
    StudentNumber
FROM [identity].StudentProfiles
ORDER BY NEWID();
GO
SELECT
    Id,
    Email
FROM [identity].Users
WHERE Email COLLATE Latin1_General_CS_AS <> LOWER(Email) COLLATE Latin1_General_CS_AS;
GO
-- 5.5: Clearly invalid emails (no @, nothing before @, or no dot after @)
SELECT
    Id,
    Email
FROM [identity].Users
WHERE Email IS NULL
   OR CHARINDEX(N'@', Email) <= 1
   OR CHARINDEX(N'.', Email, CHARINDEX(N'@', Email) + 1) = 0;
GO
-- 5.6: Distinct email providers alphabetically
SELECT DISTINCT
    LOWER(SUBSTRING(Email, CHARINDEX(N'@', Email) + 1, LEN(Email))) AS EmailProvider
FROM [identity].Users
WHERE CHARINDEX(N'@', Email) > 0
ORDER BY EmailProvider ASC;
GO
SELECT
    Id,
    FirstName,
    LastName,
    Email,
    LastLoginAtUtc
FROM [identity].Users
ORDER BY
    CASE WHEN LastLoginAtUtc IS NULL THEN 1 ELSE 0 END,
    LastLoginAtUtc DESC;
GO
-- 5.8: Every payment received during October 2026 (including late on 31 Oct)
SELECT
    Id,
    InvoiceId,
    Amount,
    CurrencyCode,
    PaidAtUtc
FROM finance.Payments
WHERE PaidAtUtc >= '2026-10-01'
  AND PaidAtUtc <  '2026-11-01';
GO
-- 5.9: Payments made between midnight and 5 AM Cairo time
SELECT
    Id,
    InvoiceId,
    Amount,
    PaidAtUtc AT TIME ZONE 'UTC' AT TIME ZONE 'Egypt Standard Time' AS PaidAtCairo
FROM finance.Payments
WHERE DATEPART(HOUR, PaidAtUtc AT TIME ZONE 'UTC' AT TIME ZONE 'Egypt Standard Time') BETWEEN 0 AND 4;
GO
-- 5.10: Attendance sessions held on a Friday
SELECT
    Id,
    SectionId,
    SessionDate,
    Topic
FROM attendance.AttendanceSessions
WHERE DATENAME(WEEKDAY, SessionDate) = N'Friday';
GO
-- 5.11: Egyptian mobile numbers only (Vodafone 010, Etisalat 011, Orange 012, WE 015)
SELECT
    Id,
    FirstName,
    LastName,
    PhoneNumber
FROM [identity].Users
WHERE (PhoneNumber LIKE N'01[0125]%'   AND LEN(PhoneNumber) = 11)
   OR (PhoneNumber LIKE N'+201[0125]%' AND LEN(PhoneNumber) = 13);
GO
-- 5.12: Mask phone numbers (first 3 and last 2 digits visible, rest stars)
SELECT
    Id,
    PhoneNumber,
    CASE
        WHEN PhoneNumber IS NULL THEN NULL
        WHEN LEN(PhoneNumber) <= 5 THEN PhoneNumber
        ELSE LEFT(PhoneNumber, 3) + REPLICATE(N'*', LEN(PhoneNumber) - 5) + RIGHT(PhoneNumber, 2)
    END AS MaskedPhone
FROM [identity].Users;
GO
-- 5.13: Running number at the end of each invoice number as an INT for sorting
SELECT
    Id,
    InvoiceNumber,
    CAST(RIGHT(InvoiceNumber, CHARINDEX(N'-', REVERSE(InvoiceNumber)) - 1) AS varchar ) AS RunningNumber
FROM finance.Invoices
WHERE CHARINDEX(N'-', InvoiceNumber) > 0
ORDER BY RunningNumber ASC;
GO
-- 5.14: Lesson length formatted as "1 h 25 min" or "Not set"
SELECT
    Id,
    Title,
    CASE
        WHEN EstimatedMinutes IS NULL THEN N'Not set'
        ELSE CONCAT(EstimatedMinutes / 60, N' h ', EstimatedMinutes % 60, N' min')
    END AS LessonLength
FROM content.Lessons;
GO
-- 5.15: Announcements mentioning a percentage (escaping % with !)
SELECT
    Id,
    Title,
    Body
FROM communication.Announcements
WHERE Title LIKE N'%[0-9]!%%' ESCAPE '!'
   OR Body  LIKE N'%[0-9]!%%' ESCAPE '!';
GO
-- 5.16: 5 largest invoices including ties
SELECT TOP (5) WITH TIES
    Id,
    InvoiceNumber,
    StudentId,
    TotalAmount
FROM finance.Invoices
ORDER BY TotalAmount DESC;
GO

-- 5.17: Top 10% of payments by amount
SELECT TOP (10) PERCENT
    Id,
    InvoiceId,
    Amount,
    PaidAtUtc
FROM finance.Payments
ORDER BY Amount DESC;
GO

-- 5.18: All sections outside Hall A, including those with NULL location
SELECT
    Id,
    CourseId,
    TermId,
    SectionCode,
    Location
FROM delivery.Sections
WHERE Location IS NULL
   OR Location NOT LIKE N'%Hall A%';
GO

-- 5.19: Unpaid/partially paid invoices with overdue status & percentage paid (safe against 0 total)
SELECT
    Id,
    InvoiceNumber,
    TotalAmount,
    PaidAmount,
    (TotalAmount - PaidAmount) AS AmountOwed,
    CASE
        WHEN PaidAmount > 0 THEN N'Partially Paid'
        ELSE N'Not Paid'
    END AS PaymentState,
    CASE
        WHEN DueAtUtc < SYSUTCDATETIME() THEN N'Overdue'
        ELSE N'Not Overdue'
    END AS OverdueStatus,
    CAST(ROUND((PaidAmount * 100.0) / NULLIF(TotalAmount, 0), 1) AS DECIMAL(5, 1)) AS PercentPaid
FROM finance.Invoices
WHERE PaidAmount < TotalAmount
ORDER BY AmountOwed DESC;
GO

-- 5.20: Users pagination (20 per page, newest first, Page 3 -> skip 40)
SELECT
    Id,
    FirstName,
    LastName,
    Email,
    CreatedAtUtc
FROM [identity].Users
ORDER BY CreatedAtUtc DESC, Id DESC
OFFSET 40 ROWS FETCH NEXT 20 ROWS ONLY;
GO

-- 5.21: Fast keyset (seek) pagination for AuditLogs (stays fast on page 10,000)
DECLARE @LastSeenId BIGINT = 1000; -- Example last seen Id on screen

SELECT TOP (50)
    Id,
    OccurredAtUtc,
    ActorUserId,
    ActionCode,
    EntityName
FROM operations.AuditLogs
WHERE Id > @LastSeenId
ORDER BY Id ASC;
GO

-- 5.22: Is taking TOP 10 without ORDER BY correct?
-- NO! Without ORDER BY, SQL Server returns 10 arbitrary rows, NOT the latest 10.
-- Correct query:
SELECT TOP (10)
    Id,
    InvoiceId,
    Amount,
    PaidAtUtc
FROM finance.Payments
ORDER BY PaidAtUtc DESC, Id DESC;
GO

-- 5.23: Challenge - 10 longest published lesson titles (> 40 chars), unique, trimmed, UPPERCASE + duration category
SELECT DISTINCT TOP (10)
    UPPER(TRIM(Title)) AS CleanTitle,
    LEN(TRIM(Title))   AS TitleLength,
    CASE
        WHEN EstimatedMinutes IS NULL THEN N'Not set'
        WHEN EstimatedMinutes <= 15   THEN N'Quick'
        WHEN EstimatedMinutes <= 45   THEN N'Standard'
        ELSE N'Long'
    END AS DurationCategory
FROM content.Lessons
WHERE IsPublished = 1
  AND LEN(TRIM(Title)) > 40
ORDER BY TitleLength DESC, CleanTitle ASC;
GO

-- 5.24: Challenge - Overdue unpaid/partially paid invoices: unique (DueMonth, Currency, PaymentState), 12 most recent
SELECT DISTINCT TOP (12)
    FORMAT(DueAtUtc, 'yyyy-MM') AS DueMonth,
    CurrencyCode,
    CASE
        WHEN PaidAmount > 0 THEN N'Partially Paid'
        ELSE N'Not Paid'
    END AS PaymentState
FROM finance.Invoices
WHERE DueAtUtc < SYSUTCDATETIME()
  AND PaidAmount < TotalAmount
ORDER BY DueMonth DESC, CurrencyCode ASC, PaymentState ASC;
GO
-- ==========================================
-- Task 6: Reading the Plan
-- ==========================================

SET STATISTICS IO, TIME ON;
GO

SELECT TOP (15)
       i.InvoiceNumber,
       sp.StudentNumber,
       i.TotalAmount - i.PaidAmount AS Remaining,
       CASE
           WHEN i.DueAtUtc < DATEADD(DAY, -60, SYSUTCDATETIME()) THEN 'Urgent'
           ELSE 'Normal'
       END AS Urgency
FROM finance.Invoices AS i
INNER JOIN [identity].StudentProfiles AS sp ON sp.Id = i.StudentId
WHERE i.PaidAmount < i.TotalAmount
  AND i.DueAtUtc < SYSUTCDATETIME()
ORDER BY Remaining DESC;
GO

SET STATISTICS IO, TIME OFF;
GO
SET STATISTICS IO ON;
GO

-- ==========================================
-- 7.1: Users registered in March 2026
-- Problem: YEAR() and MONTH() wrap the column -> Index Scan
-- ==========================================
-- BEFORE (Slow):
SELECT Id, Email
FROM [identity].Users
WHERE YEAR(CreatedAtUtc) = 2026
  AND MONTH(CreatedAtUtc) = 3;
GO

-- AFTER (Fast - Index Seek using a date range):
SELECT Id, Email
FROM [identity].Users
WHERE CreatedAtUtc >= '2026-03-01'
  AND CreatedAtUtc <  '2026-04-01';
GO

-- ==========================================
-- 7.2: Payments of the last 30 days
-- Problem: DATEDIFF() wraps PaidAtUtc -> Index Scan
-- ==========================================
-- BEFORE (Slow):
SELECT Id, InvoiceId, Amount
FROM finance.Payments
WHERE DATEDIFF(DAY, PaidAtUtc, SYSUTCDATETIME()) <= 30;
GO

-- AFTER (Fast - Index Seek, keeps exact same day-boundary logic):
SELECT Id, InvoiceId, Amount
FROM finance.Payments
WHERE PaidAtUtc >= DATEADD(DAY, -30, CAST(SYSUTCDATETIME() AS DATE));
GO

-- ==========================================
-- 7.3: Last names starting with "Abd"
-- Problem: LEFT() wraps LastName -> Index Scan
-- ==========================================
-- BEFORE (Slow):
SELECT Id, FirstName, LastName
FROM [identity].Users
WHERE LEFT(LastName, 3) = N'Abd';
GO

-- AFTER (Fast - Index Seek using prefix LIKE):
SELECT Id, FirstName, LastName
FROM [identity].Users
WHERE LastName LIKE N'Abd%';
GO

-- ==========================================
-- 7.4: AuditLogs by Id
-- Problem: Arithmetic (Id + 1) on the column -> Clustered Index Scan
-- ==========================================
-- BEFORE (Slow):
SELECT *
FROM operations.AuditLogs
WHERE Id + 1 = 50001;
GO

-- AFTER (Fast - Clustered Index Seek):
SELECT *
FROM operations.AuditLogs
WHERE Id = 50000;
GO

-- ==========================================
-- 7.5: Invoice by InvoiceNumber
-- Problem: InvoiceNumber is VARCHAR, N'...' is NVARCHAR -> Implicit Conversion warning + Index Scan
-- ==========================================
-- BEFORE (Slow):
SELECT Id, TotalAmount, PaidAmount
FROM finance.Invoices
WHERE InvoiceNumber = N'LAB-INV-2026-000001';
GO

-- AFTER (Fast - Index Seek, remove N prefix to match VARCHAR):
SELECT Id, TotalAmount, PaidAmount
FROM finance.Invoices
WHERE InvoiceNumber = 'LAB-INV-2026-000001';
GO

-- ==========================================
-- 7.6: Login screen by Email
-- Problem: UPPER() wraps Email -> Index Scan (unnecessary because DB is Case-Insensitive)
-- ==========================================
-- BEFORE (Slow):
DECLARE @Email NVARCHAR(320) = N'student1@simulation.edu';
SELECT Id, FirstName, LastName
FROM [identity].Users
WHERE UPPER(Email) = UPPER(@Email);
GO

-- AFTER (Fast - Index Seek):
DECLARE @Email NVARCHAR(320) = N'student1@simulation.edu';
SELECT Id, FirstName, LastName
FROM [identity].Users
WHERE Email = @Email;
GO

-- ==========================================
-- 7.7: Optional search parameter (@LastName)
-- Problem: Catch-all query forces one cached plan (Scan) to handle both NULL and non-NULL
-- ==========================================
-- BEFORE (Slow):
DECLARE @LastName NVARCHAR(100) = N'Hassan';
SELECT Id, FirstName, Email
FROM [identity].Users
WHERE (@LastName IS NULL OR LastName = @LastName);
GO

-- AFTER (Fast - OPTION (RECOMPILE) builds a Seek plan for the actual runtime value):
DECLARE @LastName NVARCHAR(100) = N'Hassan';
SELECT Id, FirstName, Email
FROM [identity].Users
WHERE (@LastName IS NULL OR LastName = @LastName)
OPTION (RECOMPILE);
GO

-- ==========================================
-- 7.8: Another Non-SARGable WHERE example (ISNULL on indexed column)
-- Problem: Wrapping LastName in ISNULL() prevents Index Seek -> Index Scan
-- ==========================================
-- BEFORE (Slow):
SELECT Id, FirstName, Email
FROM [identity].Users
WHERE ISNULL(LastName, N'') = N'Hassan';
GO

-- AFTER (Fast - Index Seek):
SELECT Id, FirstName, Email
FROM [identity].Users
WHERE LastName = N'Hassan';
GO

SET STATISTICS IO OFF;
GO
-- ==========================================
-- Task 8: When the Estimate Is Wrong (TempDB Spill)
-- ==========================================

-- 1. Build a large practice table (will also be reused in Task 9)
DROP TABLE IF EXISTS dbo.LabSpillDemo;
GO

CREATE TABLE dbo.LabSpillDemo (
    Id       INT IDENTITY(1,1) PRIMARY KEY,
    Category NVARCHAR(50)  NOT NULL,
    SortVal  INT           NOT NULL,
    Payload  NVARCHAR(400) NOT NULL
);
GO

-- 2. Insert only 10 rows and update statistics (SQL Server thinks table has 10 rows)
INSERT INTO dbo.LabSpillDemo (Category, SortVal, Payload)
SELECT TOP (10)
    CONCAT(N'Cat-', ABS(CHECKSUM(NEWID())) % 20),
    1,
    REPLICATE(N'X', 350)
FROM sys.all_objects;
GO

UPDATE STATISTICS dbo.LabSpillDemo WITH FULLSCAN;
GO

-- 3. Turn OFF auto-update stats on this table ONLY to simulate stale statistics
EXEC sp_autostats 'dbo.LabSpillDemo', 'OFF';
GO

-- 4. Now insert 150,000 rows while stats still say "10 rows"
INSERT INTO dbo.LabSpillDemo (Category, SortVal, Payload)
SELECT TOP (150000)
    CONCAT(N'Cat-', ABS(CHECKSUM(NEWID())) % 20),
    1,
    CONCAT(RIGHT(CONCAT('000000', ROW_NUMBER() OVER (ORDER BY (SELECT NULL))), 6), N'-', REPLICATE(N'A', 350))
FROM sys.all_objects a
CROSS JOIN sys.all_objects b;
GO

-- BEFORE FIX: Table Variable (@T) has no statistics -> SQL estimates 1 row, gets 150,010 -> TempDB Spill!
DECLARE @T TABLE (Id INT, Category NVARCHAR(50));

INSERT INTO @T (Id, Category)
SELECT Id, Category FROM dbo.LabSpillDemo;

SELECT Id, Category
FROM @T
ORDER BY Category DESC
OPTION (MAXDOP 1);
GO

-- AFTER FIX: Temp Table (#T) has real statistics -> SQL estimates 150,010 rows -> Accurate Memory Grant, NO Warning!
DROP TABLE IF EXISTS #T;

SELECT Id, Category
INTO #T
FROM dbo.LabSpillDemo;

SELECT Id, Category
FROM #T
ORDER BY Category DESC
OPTION (MAXDOP 1);
GO
-- ==========================================
-- Task 9: One of Each (DISTINCT)

-- 9.1: DISTINCT on an unindexed column (Category) -> Uses Hash Match (Aggregate)
SELECT DISTINCT Category
FROM dbo.LabSpillDemo;
GO

-- 9.2: DISTINCT on a unique/PK column (Id) -> Optimizer removes DISTINCT completely!
SELECT DISTINCT Id
FROM dbo.LabSpillDemo;
GO
-- ==========================================
-- Task 11: End of Semester Changes
-- ==========================================

-- 11.1: Raise pass mark of every DSAI course to 65
UPDATE c
SET c.PassingScore = 65
FROM academic.Courses AS c
INNER JOIN academic.Departments AS d ON d.Id = c.DepartmentId
WHERE d.Code = N'DSAI';
GO


-- 11.3: Remove the Teaching Assistant role
-- (Delete from junction table first if there is a FK constraint)
DELETE ur
FROM [identity].UserRoles AS ur
INNER JOIN [identity].Roles AS r ON r.Id = ur.RoleId
WHERE r.Name = N'Teaching Assistant';

DELETE FROM [identity].Roles
WHERE Name = N'Teaching Assistant';
GO

-- 11.4: Payment staging table -> load 3 rows -> empty it the fastest way (TRUNCATE)
DROP TABLE IF EXISTS finance.PaymentStaging;
GO

CREATE TABLE finance.PaymentStaging (
    Id        INT IDENTITY(1,1) PRIMARY KEY,
    InvoiceId INT           NOT NULL,
    Amount    DECIMAL(18,2) NOT NULL,
    PaidAtUtc DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

INSERT INTO finance.PaymentStaging (InvoiceId, Amount)
VALUES (1, 1500.00),
       (2, 2250.50),
       (3, 900.00);
GO

-- Fastest way to empty a table (minimally logged, resets identity, deallocates pages):
TRUNCATE TABLE finance.PaymentStaging;
GO

-- 11.5: Clean up all practice tables safely
DROP TABLE IF EXISTS finance.PaymentStaging;
DROP TABLE IF EXISTS dbo.LabSpillDemo;

GO
-- ==========================================
-- Task 12: The Auditors Are Coming (OUTPUT)
-- ==========================================

-- 12.1: Pass-mark change history table + UPDATE with OUTPUT INTO
DROP TABLE IF EXISTS academic.PassMarkAudit;
GO

CREATE TABLE academic.PassMarkAudit (
    AuditId     INT IDENTITY(1,1) PRIMARY KEY,
    CourseId    INT           NOT NULL,
    OldPassMark DECIMAL(5,2)  NOT NULL,
    NewPassMark DECIMAL(5,2)  NOT NULL,
    ChangedAtUtc DATETIME2    NOT NULL DEFAULT SYSUTCDATETIME(),
    ChangedBy   SYSNAME       NOT NULL DEFAULT SUSER_SNAME()
);
GO

-- ==========================================
-- Task 13: The Nightly Website Sync (MERGE)
-- ==========================================

-- 1. Create the public website course catalog table


CREATE TABLE dbo.WebsiteCourseCatalog (
    CourseId    INT           PRIMARY KEY,
    Code        NVARCHAR(50)  NOT NULL,
    Title       NVARCHAR(200) NOT NULL,
    Credits     INT           NOT NULL,
    IsVisible   BIT           NOT NULL DEFAULT 1,
    SyncedAtUtc DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

-- 2. RUN 1 (Initial Sync — inserts all active courses)
MERGE INTO dbo.WebsiteCourseCatalog AS target
USING academic.Courses AS source
   ON target.CourseId = source.Id

-- New active course -> Insert into website
WHEN NOT MATCHED BY TARGET AND source.IsActive = 1 THEN
    INSERT (CourseId, Code, Title, Credits, IsVisible, SyncedAtUtc)
    VALUES (source.Id, source.Code, source.Title, source.[CreditHours], 1, SYSUTCDATETIME())

-- Existing course changed OR deactivated -> Update / Hide (single WHEN MATCHED UPDATE)
WHEN MATCHED AND (
    (source.IsActive = 1 AND (
           target.Code      <> source.Code
        OR target.Title     <> source.Title
        OR target.Credits   <> source.[CreditHours]
        OR target.IsVisible = 0
    ))
    OR (source.IsActive = 0 AND target.IsVisible = 1)
) THEN
    UPDATE SET
        target.Code        = CASE WHEN source.IsActive = 1 THEN source.Code    ELSE target.Code    END,
        target.Title       = CASE WHEN source.IsActive = 1 THEN source.Title   ELSE target.Title   END,
        target.Credits     = CASE WHEN source.IsActive = 1 THEN source.[CreditHours] ELSE target.Credits END,
        target.IsVisible   = source.IsActive,
        target.SyncedAtUtc = SYSUTCDATETIME()

OUTPUT
    $action AS SyncAction,
    inserted.CourseId,
    deleted.Title      AS OldTitle,
    inserted.Title     AS NewTitle,
    deleted.IsVisible  AS OldVisible,
    inserted.IsVisible AS NewVisible;
GO

-- 3. TEST: Rename one course and deactivate another
UPDATE academic.Courses
SET Title = CONCAT(Title, N' (Updated)')
WHERE Id = (SELECT MIN(Id) FROM academic.Courses WHERE IsActive = 1);

UPDATE academic.Courses
SET IsActive = 0
WHERE Id = (SELECT MAX(Id) FROM academic.Courses WHERE IsActive = 1);
GO

-- 4. RUN 2 (Should show 2 UPDATEs: 1 renamed, 1 hidden)
MERGE INTO dbo.WebsiteCourseCatalog AS target
USING academic.Courses AS source
   ON target.CourseId = source.Id
WHEN NOT MATCHED BY TARGET AND source.IsActive = 1 THEN
    INSERT (CourseId, Code, Title, Credits, IsVisible, SyncedAtUtc)
    VALUES (source.Id, source.Code, source.Title, source.[CreditHours], 1, SYSUTCDATETIME())
WHEN MATCHED AND (
    (source.IsActive = 1 AND (
           target.Code      <> source.Code
        OR target.Title     <> source.Title
        OR target.Credits   <> source.[CreditHours]
        OR target.IsVisible = 0
    ))
    OR (source.IsActive = 0 AND target.IsVisible = 1)
) THEN
    UPDATE SET
        target.Code        = CASE WHEN source.IsActive = 1 THEN source.Code    ELSE target.Code    END,
        target.Title       = CASE WHEN source.IsActive = 1 THEN source.Title   ELSE target.Title   END,
        target.Credits     = CASE WHEN source.IsActive = 1 THEN source.[CreditHours] ELSE target.Credits END,
        target.IsVisible   = source.IsActive,
        target.SyncedAtUtc = SYSUTCDATETIME()
OUTPUT
    $action AS SyncAction,
    inserted.CourseId,
    deleted.Title      AS OldTitle,
    inserted.Title     AS NewTitle,
    deleted.IsVisible  AS OldVisible,
    inserted.IsVisible AS NewVisible;
GO

-- 5. RUN 3 (Idempotency check — MUST return 0 rows / change nothing!)
MERGE INTO dbo.WebsiteCourseCatalog AS target
USING academic.Courses AS source
   ON target.CourseId = source.Id
WHEN NOT MATCHED BY TARGET AND source.IsActive = 1 THEN
    INSERT (CourseId, Code, Title, Credits, IsVisible, SyncedAtUtc)
    VALUES (source.Id, source.Code, source.Title, source.[CreditHours], 1, SYSUTCDATETIME())
WHEN MATCHED AND (
    (source.IsActive = 1 AND (
           target.Code      <> source.Code
        OR target.Title     <> source.Title
        OR target.Credits   <> source.[CreditHours]
        OR target.IsVisible = 0
    ))
    OR (source.IsActive = 0 AND target.IsVisible = 1)
) THEN
    UPDATE SET
        target.Code        = CASE WHEN source.IsActive = 1 THEN source.Code    ELSE target.Code    END,
        target.Title       = CASE WHEN source.IsActive = 1 THEN source.Title   ELSE target.Title   END,
        target.Credits     = CASE WHEN source.IsActive = 1 THEN source.[CreditHours] ELSE target.Credits END,
        target.IsVisible   = source.IsActive,
        target.SyncedAtUtc = SYSUTCDATETIME()
OUTPUT
    $action AS SyncAction,
    inserted.CourseId,
    deleted.Title      AS OldTitle,
    inserted.Title     AS NewTitle,
    deleted.IsVisible  AS OldVisible,
    inserted.IsVisible AS NewVisible;
GO