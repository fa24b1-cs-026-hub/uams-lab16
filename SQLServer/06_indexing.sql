/* UAMS Final Project - Part 6: Indexing
   Run one PART at a time: select it, then press Ctrl+Shift+E.
   dbo.AttendanceTest is a separate performance-test table (fictional data),
   so the real UAMS records stay unchanged. */

/* PART A: setup 50,000 rows (run once) */
USE UAMS_Lab16;
GO
DROP TABLE IF EXISTS dbo.AttendanceTest;
CREATE TABLE dbo.AttendanceTest (
    AttendanceID INT IDENTITY(1,1) CONSTRAINT PK_AttendanceTest PRIMARY KEY,
    EnrollmentID INT NOT NULL,
    ClassDate    DATE NOT NULL,
    Status       VARCHAR(8) NOT NULL
);
WITH Numbers AS (
    SELECT TOP (50000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS n
    FROM sys.all_objects a CROSS JOIN sys.all_objects b
)
INSERT INTO dbo.AttendanceTest (EnrollmentID, ClassDate, Status)
SELECT n % 500 + 1, DATEADD(DAY, n / 500, '2026-01-01'),
       CASE WHEN n % 7 = 0 THEN 'Absent' ELSE 'Present' END
FROM Numbers;
SELECT COUNT(*) AS TotalRows FROM dbo.AttendanceTest;
GO

/* PART B: BEFORE index (turn on Actual Plan first) */
USE UAMS_Lab16;
SET STATISTICS IO ON;
SELECT ClassDate, Status
FROM dbo.AttendanceTest
WHERE EnrollmentID = 42
ORDER BY ClassDate;
SET STATISTICS IO OFF;
GO

/* PART C: create indexes */
USE UAMS_Lab16;
CREATE INDEX IX_AttendanceTest_Enrollment
ON dbo.AttendanceTest (EnrollmentID, ClassDate) INCLUDE (Status);

-- Useful real index: class list of a section
CREATE INDEX IX_Enrollment_Section
ON Academic.Enrollment (SectionID) INCLUDE (StudentID, Status);
GO

/* PART D: AFTER index (same query as Part B) */
USE UAMS_Lab16;
SET STATISTICS IO ON;
SELECT ClassDate, Status
FROM dbo.AttendanceTest
WHERE EnrollmentID = 42
ORDER BY ClassDate;
SET STATISTICS IO OFF;
GO