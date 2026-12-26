/* UAMS Final Project - Fictional sample data
   Run once, after 02_create_tables.sql, on empty tables. */
SET NOEXEC OFF;
GO
USE UAMS_Lab16;
GO
IF DB_NAME() <> 'UAMS_Lab16' SET NOEXEC ON;
GO
SET XACT_ABORT ON;
SET QUOTED_IDENTIFIER ON;
IF EXISTS (SELECT 1 FROM Academic.Department)
BEGIN
    PRINT 'Data already exists. To reload, run 02 again, then 03.';
    SET NOEXEC ON;
END
GO
BEGIN TRANSACTION;

INSERT INTO Academic.Department (DeptCode, DeptName) VALUES
('CS','Computer Science'), ('SE','Software Engineering'), ('MATH','Mathematics');

INSERT INTO Academic.Program (DepartmentID, ProgramName, DurationYears) VALUES
(1,'BS Computer Science',4), (2,'BS Software Engineering',4), (3,'BS Mathematics',4);

INSERT INTO Academic.Student (ProgramID, RegNo, FullName, Email, DateOfBirth, AdmissionDate) VALUES
(1,'BCS-001','Ali Raza','ali.raza@example.com','2004-03-12','2025-09-01'),
(1,'BCS-002','Sara Khan','sara.khan@example.com','2005-01-25','2025-09-01'),
(2,'BSE-001','Hamza Tariq','hamza.tariq@example.com','2004-07-08','2025-09-01'),
(2,'BSE-002','Ayesha Noor','ayesha.noor@example.com','2005-05-19','2025-09-01'),
(3,'BSM-001','Bilal Ahmed','bilal.ahmed@example.com','2003-11-30','2025-09-01'),
(1,'BCS-003','Hina Malik','hina.malik@example.com','2004-09-14','2025-09-01');

INSERT INTO Academic.Instructor (DepartmentID, FullName, Email, HireDate) VALUES
(1,'Dr. Imran Shah','imran.shah@example.com','2018-08-15'),
(1,'Ms. Nadia Iqbal','nadia.iqbal@example.com','2020-02-01'),
(2,'Mr. Usman Ali','usman.ali@example.com','2021-09-01'),
(3,'Dr. Farah Zaidi','farah.zaidi@example.com','2017-01-10');

INSERT INTO Academic.Course (DepartmentID, CourseCode, CourseName, CreditHours) VALUES
(1,'CS301','Advanced Database Systems',3),
(1,'CS302','Operating Systems',3),
(2,'SE201','Software Engineering',3),
(3,'MT205','Statistics',3),
(1,'CS201','Data Structures',4);

INSERT INTO Academic.Semester (SemesterName, StartDate, EndDate) VALUES
('Spring 2026','2026-02-02','2026-06-12'),
('Fall 2026','2026-09-07','2027-01-15');

INSERT INTO Academic.Section (CourseID, SemesterID, InstructorID, SectionName, Capacity) VALUES
(1,2,1,'A',40), (2,2,2,'A',35), (3,2,3,'B',40), (4,2,4,'A',30), (5,1,2,'A',40);

INSERT INTO Academic.Enrollment (StudentID, SectionID, EnrollDate, Status) VALUES
(1,1,'2026-09-07','Enrolled'), (1,2,'2026-09-07','Enrolled'),
(2,1,'2026-09-07','Enrolled'), (2,3,'2026-09-08','Enrolled'),
(3,3,'2026-09-08','Enrolled'), (3,4,'2026-09-08','Enrolled'),
(4,1,'2026-09-09','Enrolled'), (5,4,'2026-09-09','Enrolled'),
(6,2,'2026-09-09','Enrolled'), (1,5,'2026-02-02','Completed');

INSERT INTO Academic.Assessment (SectionID, Title, AssessmentType, MaxMarks, Weightage) VALUES
(1,'Quiz 1','Quiz',10,10), (1,'Mid Term','Mid',30,30), (2,'Quiz 1','Quiz',10,10),
(3,'Assignment 1','Assignment',20,10), (4,'Mid Term','Mid',30,30), (5,'Final Exam','Final',50,50);

INSERT INTO Academic.Result (EnrollmentID, AssessmentID, ObtainedMarks) VALUES
(1,1,8), (3,1,9), (7,1,6), (1,2,24), (3,2,27), (7,2,19),
(2,3,7), (9,3,8), (4,4,17), (5,4,15), (6,5,22), (8,5,25), (10,6,41);

INSERT INTO Academic.Fee (StudentID, SemesterID, Amount, DueDate, PaidDate, Status) VALUES
(1,1,85000,'2026-02-20','2026-02-15','Paid'),
(1,2,90000,'2026-09-25','2026-09-20','Paid'),
(2,2,90000,'2026-09-25','2026-09-24','Paid'),
(3,2,88000,'2026-09-25',NULL,'Unpaid'),
(4,2,88000,'2026-09-25','2026-09-18','Paid'),
(5,2,70000,'2026-09-25',NULL,'Unpaid'),
(6,2,90000,'2026-09-25',NULL,'Unpaid');

INSERT INTO Academic.Attendance (EnrollmentID, ClassDate, Status) VALUES
(1,'2026-09-14','Present'), (3,'2026-09-14','Present'), (7,'2026-09-14','Absent'),
(1,'2026-09-21','Late'), (3,'2026-09-21','Present'), (7,'2026-09-21','Present'),
(2,'2026-09-15','Present'), (9,'2026-09-15','Absent'),
(4,'2026-09-16','Present'), (5,'2026-09-16','Present');

COMMIT TRANSACTION;
GO
-- Referential integrity test: StudentID 999 does not exist, so this must fail
BEGIN TRY
    INSERT INTO Academic.Enrollment (StudentID, SectionID) VALUES (999, 1);
END TRY
BEGIN CATCH
    SELECT 'Invalid insert rejected' AS TestResult, ERROR_MESSAGE() AS Reason;
END CATCH;
GO
-- Row counts
SELECT 'Department' AS TableName, COUNT(*) AS TotalRows FROM Academic.Department
UNION ALL SELECT 'Program', COUNT(*) FROM Academic.Program
UNION ALL SELECT 'Student', COUNT(*) FROM Academic.Student
UNION ALL SELECT 'Instructor', COUNT(*) FROM Academic.Instructor
UNION ALL SELECT 'Course', COUNT(*) FROM Academic.Course
UNION ALL SELECT 'Semester', COUNT(*) FROM Academic.Semester
UNION ALL SELECT 'Section', COUNT(*) FROM Academic.Section
UNION ALL SELECT 'Enrollment', COUNT(*) FROM Academic.Enrollment
UNION ALL SELECT 'Assessment', COUNT(*) FROM Academic.Assessment
UNION ALL SELECT 'Result', COUNT(*) FROM Academic.Result
UNION ALL SELECT 'Fee', COUNT(*) FROM Academic.Fee
UNION ALL SELECT 'Attendance', COUNT(*) FROM Academic.Attendance;
GO
SET NOEXEC OFF;
GO