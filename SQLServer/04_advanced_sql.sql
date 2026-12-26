/* UAMS Final Project - Part 4: Advanced SQL. Run after 03_insert_data.sql. */
SET NOEXEC OFF;
GO
USE UAMS_Lab16;
GO
IF DB_NAME() <> 'UAMS_Lab16' SET NOEXEC ON;
GO

/* Q1 JOIN: students with their program and department */
SELECT s.RegNo, s.FullName, p.ProgramName, d.DeptName
FROM Academic.Student s
JOIN Academic.Program p ON p.ProgramID = s.ProgramID
JOIN Academic.Department d ON d.DepartmentID = p.DepartmentID
ORDER BY s.RegNo;

/* Q2 JOIN: who is enrolled in which course and section */
SELECT s.FullName, c.CourseName, sec.SectionName, sm.SemesterName, e.Status
FROM Academic.Enrollment e
JOIN Academic.Student s ON s.StudentID = e.StudentID
JOIN Academic.Section sec ON sec.SectionID = e.SectionID
JOIN Academic.Course c ON c.CourseID = sec.CourseID
JOIN Academic.Semester sm ON sm.SemesterID = sec.SemesterID
ORDER BY s.FullName, c.CourseName;

/* Q3 LEFT JOIN: instructor teaching load, including zero */
SELECT i.FullName, COUNT(sec.SectionID) AS TotalSections
FROM Academic.Instructor i
LEFT JOIN Academic.Section sec ON sec.InstructorID = i.InstructorID
GROUP BY i.InstructorID, i.FullName
ORDER BY TotalSections DESC;

/* Q4 Scalar subquery: fees above the average fee */
SELECT s.FullName, f.Amount
FROM Academic.Fee f
JOIN Academic.Student s ON s.StudentID = f.StudentID
WHERE f.Amount > (SELECT AVG(Amount) FROM Academic.Fee);

/* Q5 Correlated subquery: marks above that assessment's average */
SELECT r.EnrollmentID, r.AssessmentID, r.ObtainedMarks
FROM Academic.Result r
WHERE r.ObtainedMarks > (SELECT AVG(r2.ObtainedMarks)
                         FROM Academic.Result r2
                         WHERE r2.AssessmentID = r.AssessmentID);

/* Q6 EXISTS: students with an unpaid fee */
SELECT s.RegNo, s.FullName
FROM Academic.Student s
WHERE EXISTS (SELECT 1 FROM Academic.Fee f
              WHERE f.StudentID = s.StudentID AND f.Status = 'Unpaid');

/* Q7 CTE: attendance percentage (Late counts as attended) */
WITH AttendanceSummary AS (
    SELECT EnrollmentID, COUNT(*) AS Classes,
           SUM(CASE WHEN Status IN ('Present','Late') THEN 1 ELSE 0 END) AS Attended
    FROM Academic.Attendance
    GROUP BY EnrollmentID
)
SELECT s.FullName, e.SectionID,
       CAST(100.0 * a.Attended / a.Classes AS DECIMAL(5,2)) AS AttendancePercent
FROM AttendanceSummary a
JOIN Academic.Enrollment e ON e.EnrollmentID = a.EnrollmentID
JOIN Academic.Student s ON s.StudentID = e.StudentID;

/* Q8 Window RANK: position within each assessment */
SELECT a.SectionID, a.Title, s.FullName, r.ObtainedMarks,
       RANK() OVER (PARTITION BY a.AssessmentID ORDER BY r.ObtainedMarks DESC) AS Position
FROM Academic.Result r
JOIN Academic.Assessment a ON a.AssessmentID = r.AssessmentID
JOIN Academic.Enrollment e ON e.EnrollmentID = r.EnrollmentID
JOIN Academic.Student s ON s.StudentID = e.StudentID;

/* Q9 Window running total: fee billed per student over time */
SELECT StudentID, SemesterID, Amount,
       SUM(Amount) OVER (PARTITION BY StudentID ORDER BY SemesterID) AS RunningTotal
FROM Academic.Fee;
GO

/* VIEW: reusable enrollment details */
CREATE OR ALTER VIEW Academic.vw_EnrollmentDetails AS
SELECT e.EnrollmentID, s.StudentID, s.RegNo, s.FullName, c.CourseCode, c.CourseName,
       sec.SectionName, sm.SemesterName, e.Status
FROM Academic.Enrollment e
JOIN Academic.Student s ON s.StudentID = e.StudentID
JOIN Academic.Section sec ON sec.SectionID = e.SectionID
JOIN Academic.Course c ON c.CourseID = sec.CourseID
JOIN Academic.Semester sm ON sm.SemesterID = sec.SemesterID;
GO
SELECT RegNo, FullName, CourseCode, SemesterName, Status
FROM Academic.vw_EnrollmentDetails
ORDER BY RegNo;
GO

/* STORED PROCEDURE: courses of one student */
CREATE OR ALTER PROCEDURE Academic.usp_StudentCourses @StudentID INT AS
BEGIN
    SET NOCOUNT ON;
    SELECT RegNo, FullName, CourseCode, CourseName, SemesterName, Status
    FROM Academic.vw_EnrollmentDetails
    WHERE StudentID = @StudentID
    ORDER BY SemesterName, CourseCode;
END;
GO
EXEC Academic.usp_StudentCourses @StudentID = 1;
GO

/* TRIGGER: marks cannot exceed MaxMarks, and the assessment
   must belong to the same section as the enrollment */
CREATE OR ALTER TRIGGER Academic.trg_Result_Validate
ON Academic.Result AFTER INSERT, UPDATE AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted i
               JOIN Academic.Assessment a ON a.AssessmentID = i.AssessmentID
               JOIN Academic.Enrollment e ON e.EnrollmentID = i.EnrollmentID
               WHERE i.ObtainedMarks > a.MaxMarks OR a.SectionID <> e.SectionID)
        THROW 50001, 'Invalid result: marks exceed maximum or section does not match.', 1;
END;
GO
/* Trigger test: 15 marks in a 10-mark quiz must be rejected */
BEGIN TRY
    UPDATE Academic.Result SET ObtainedMarks = 15
    WHERE EnrollmentID = 1 AND AssessmentID = 1;
END TRY
BEGIN CATCH
    SELECT 'Trigger rejected the update' AS TestResult, ERROR_MESSAGE() AS Reason;
END CATCH;

SELECT EnrollmentID, AssessmentID, ObtainedMarks
FROM Academic.Result
WHERE EnrollmentID = 1 AND AssessmentID = 1;
GO
SET NOEXEC OFF;
GO