/* UAMS Final Project - Schema and tables (SQL Server)
   Run after 01_create_database.sql.
   WARNING: re-running this drops these tables and all their data. */
USE UAMS_Lab16;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
IF SCHEMA_ID('Academic') IS NULL EXEC('CREATE SCHEMA Academic');
GO
-- Drop children first, then parents
DROP TABLE IF EXISTS Academic.AppUser, Academic.Attendance, Academic.Result,
    Academic.Assessment, Academic.Fee, Academic.Enrollment, Academic.Section,
    Academic.Semester, Academic.Course, Academic.Instructor, Academic.Student,
    Academic.Program, Academic.Department;
GO

CREATE TABLE Academic.Department (
    DepartmentID INT IDENTITY(1,1) CONSTRAINT PK_Department PRIMARY KEY,
    DeptCode     VARCHAR(10)  NOT NULL CONSTRAINT UQ_Department_Code UNIQUE,
    DeptName     VARCHAR(100) NOT NULL CONSTRAINT UQ_Department_Name UNIQUE
);

CREATE TABLE Academic.Program (
    ProgramID     INT IDENTITY(1,1) CONSTRAINT PK_Program PRIMARY KEY,
    DepartmentID  INT NOT NULL CONSTRAINT FK_Program_Department REFERENCES Academic.Department(DepartmentID),
    ProgramName   VARCHAR(100) NOT NULL CONSTRAINT UQ_Program_Name UNIQUE,
    DurationYears TINYINT NOT NULL CONSTRAINT DF_Program_Duration DEFAULT 4
        CONSTRAINT CK_Program_Duration CHECK (DurationYears BETWEEN 1 AND 6)
);

CREATE TABLE Academic.Student (
    StudentID     INT IDENTITY(1,1) CONSTRAINT PK_Student PRIMARY KEY,
    ProgramID     INT NOT NULL CONSTRAINT FK_Student_Program REFERENCES Academic.Program(ProgramID),
    RegNo         VARCHAR(20)  NOT NULL CONSTRAINT UQ_Student_RegNo UNIQUE,
    FullName      VARCHAR(100) NOT NULL,
    Email         VARCHAR(120) NOT NULL CONSTRAINT UQ_Student_Email UNIQUE,
    DateOfBirth   DATE NOT NULL,
    AdmissionDate DATE NOT NULL CONSTRAINT DF_Student_Admission DEFAULT CAST(GETDATE() AS DATE),
    CONSTRAINT CK_Student_Dates CHECK (DateOfBirth < AdmissionDate)
);

CREATE TABLE Academic.Instructor (
    InstructorID INT IDENTITY(1,1) CONSTRAINT PK_Instructor PRIMARY KEY,
    DepartmentID INT NOT NULL CONSTRAINT FK_Instructor_Department REFERENCES Academic.Department(DepartmentID),
    FullName     VARCHAR(100) NOT NULL,
    Email        VARCHAR(120) NOT NULL CONSTRAINT UQ_Instructor_Email UNIQUE,
    HireDate     DATE NOT NULL CONSTRAINT DF_Instructor_Hire DEFAULT CAST(GETDATE() AS DATE)
);

CREATE TABLE Academic.Course (
    CourseID     INT IDENTITY(1,1) CONSTRAINT PK_Course PRIMARY KEY,
    DepartmentID INT NOT NULL CONSTRAINT FK_Course_Department REFERENCES Academic.Department(DepartmentID),
    CourseCode   VARCHAR(10)  NOT NULL CONSTRAINT UQ_Course_Code UNIQUE,
    CourseName   VARCHAR(100) NOT NULL,
    CreditHours  TINYINT NOT NULL CONSTRAINT DF_Course_Credit DEFAULT 3
        CONSTRAINT CK_Course_Credit CHECK (CreditHours BETWEEN 1 AND 6)
);

CREATE TABLE Academic.Semester (
    SemesterID   INT IDENTITY(1,1) CONSTRAINT PK_Semester PRIMARY KEY,
    SemesterName VARCHAR(20) NOT NULL CONSTRAINT UQ_Semester_Name UNIQUE,
    StartDate    DATE NOT NULL,
    EndDate      DATE NOT NULL,
    CONSTRAINT CK_Semester_Dates CHECK (EndDate > StartDate)
);

CREATE TABLE Academic.Section (
    SectionID    INT IDENTITY(1,1) CONSTRAINT PK_Section PRIMARY KEY,
    CourseID     INT NOT NULL CONSTRAINT FK_Section_Course REFERENCES Academic.Course(CourseID),
    SemesterID   INT NOT NULL CONSTRAINT FK_Section_Semester REFERENCES Academic.Semester(SemesterID),
    InstructorID INT NULL CONSTRAINT FK_Section_Instructor REFERENCES Academic.Instructor(InstructorID),
    SectionName  VARCHAR(10) NOT NULL,
    Capacity     INT NOT NULL CONSTRAINT DF_Section_Capacity DEFAULT 40
        CONSTRAINT CK_Section_Capacity CHECK (Capacity BETWEEN 1 AND 100),
    CONSTRAINT UQ_Section UNIQUE (CourseID, SemesterID, SectionName)
);

CREATE TABLE Academic.Enrollment (
    EnrollmentID INT IDENTITY(1,1) CONSTRAINT PK_Enrollment PRIMARY KEY,
    StudentID    INT NOT NULL CONSTRAINT FK_Enrollment_Student REFERENCES Academic.Student(StudentID),
    SectionID    INT NOT NULL CONSTRAINT FK_Enrollment_Section REFERENCES Academic.Section(SectionID),
    EnrollDate   DATE NOT NULL CONSTRAINT DF_Enrollment_Date DEFAULT CAST(GETDATE() AS DATE),
    Status       VARCHAR(10) NOT NULL CONSTRAINT DF_Enrollment_Status DEFAULT 'Enrolled'
        CONSTRAINT CK_Enrollment_Status CHECK (Status IN ('Enrolled','Dropped','Completed')),
    CONSTRAINT UQ_Enrollment UNIQUE (StudentID, SectionID)
);

CREATE TABLE Academic.Assessment (
    AssessmentID   INT IDENTITY(1,1) CONSTRAINT PK_Assessment PRIMARY KEY,
    SectionID      INT NOT NULL CONSTRAINT FK_Assessment_Section REFERENCES Academic.Section(SectionID),
    Title          VARCHAR(100) NOT NULL,
    AssessmentType VARCHAR(12) NOT NULL
        CONSTRAINT CK_Assessment_Type CHECK (AssessmentType IN ('Quiz','Assignment','Mid','Final','Lab')),
    MaxMarks       DECIMAL(5,2) NOT NULL CONSTRAINT CK_Assessment_Max CHECK (MaxMarks > 0),
    Weightage      DECIMAL(5,2) NOT NULL CONSTRAINT CK_Assessment_Weight CHECK (Weightage BETWEEN 0 AND 100),
    CONSTRAINT UQ_Assessment UNIQUE (SectionID, Title)
);

CREATE TABLE Academic.Result (
    ResultID      INT IDENTITY(1,1) CONSTRAINT PK_Result PRIMARY KEY,
    EnrollmentID  INT NOT NULL CONSTRAINT FK_Result_Enrollment REFERENCES Academic.Enrollment(EnrollmentID),
    AssessmentID  INT NOT NULL CONSTRAINT FK_Result_Assessment REFERENCES Academic.Assessment(AssessmentID),
    ObtainedMarks DECIMAL(5,2) NOT NULL CONSTRAINT CK_Result_Marks CHECK (ObtainedMarks >= 0),
    CONSTRAINT UQ_Result UNIQUE (EnrollmentID, AssessmentID)
);

CREATE TABLE Academic.Fee (
    FeeID      INT IDENTITY(1,1) CONSTRAINT PK_Fee PRIMARY KEY,
    StudentID  INT NOT NULL CONSTRAINT FK_Fee_Student REFERENCES Academic.Student(StudentID),
    SemesterID INT NOT NULL CONSTRAINT FK_Fee_Semester REFERENCES Academic.Semester(SemesterID),
    Amount     DECIMAL(10,2) NOT NULL CONSTRAINT CK_Fee_Amount CHECK (Amount > 0),
    DueDate    DATE NOT NULL,
    PaidDate   DATE NULL,
    Status     VARCHAR(10) NOT NULL CONSTRAINT DF_Fee_Status DEFAULT 'Unpaid'
        CONSTRAINT CK_Fee_Status CHECK (Status IN ('Unpaid','Paid')),
    CONSTRAINT UQ_Fee UNIQUE (StudentID, SemesterID),
    CONSTRAINT CK_Fee_Paid CHECK ((Status = 'Paid' AND PaidDate IS NOT NULL)
                               OR (Status = 'Unpaid' AND PaidDate IS NULL))
);

CREATE TABLE Academic.Attendance (
    AttendanceID INT IDENTITY(1,1) CONSTRAINT PK_Attendance PRIMARY KEY,
    EnrollmentID INT NOT NULL CONSTRAINT FK_Attendance_Enrollment REFERENCES Academic.Enrollment(EnrollmentID),
    ClassDate    DATE NOT NULL,
    Status       VARCHAR(8) NOT NULL CONSTRAINT DF_Attendance_Status DEFAULT 'Present'
        CONSTRAINT CK_Attendance_Status CHECK (Status IN ('Present','Absent','Late')),
    CONSTRAINT UQ_Attendance UNIQUE (EnrollmentID, ClassDate)
);

CREATE TABLE Academic.AppUser (
    UserID       INT IDENTITY(1,1) CONSTRAINT PK_AppUser PRIMARY KEY,
    Username     VARCHAR(50)  NOT NULL CONSTRAINT UQ_AppUser_Username UNIQUE,
    PasswordHash VARCHAR(100) NOT NULL,
    Role         VARCHAR(10)  NOT NULL,
    StudentID    INT NULL CONSTRAINT FK_AppUser_Student REFERENCES Academic.Student(StudentID),
    InstructorID INT NULL CONSTRAINT FK_AppUser_Instructor REFERENCES Academic.Instructor(InstructorID),
    CONSTRAINT CK_AppUser_Role CHECK (
           (Role = 'Admin'      AND StudentID IS NULL     AND InstructorID IS NULL)
        OR (Role = 'Student'    AND StudentID IS NOT NULL AND InstructorID IS NULL)
        OR (Role = 'Instructor' AND StudentID IS NULL     AND InstructorID IS NOT NULL))
);
GO
-- Filtered indexes: unique when a value exists, many NULLs allowed
CREATE UNIQUE INDEX UX_AppUser_Student ON Academic.AppUser(StudentID) WHERE StudentID IS NOT NULL;
CREATE UNIQUE INDEX UX_AppUser_Instructor ON Academic.AppUser(InstructorID) WHERE InstructorID IS NOT NULL;
GO
-- Verification: should return 13 rows
SELECT TABLE_SCHEMA, TABLE_NAME
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA = 'Academic'
ORDER BY TABLE_NAME;
GO