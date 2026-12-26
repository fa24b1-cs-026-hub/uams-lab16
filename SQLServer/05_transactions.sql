/* UAMS Final Project - Part 5: Transactions and ACID (test data only) */
SET NOEXEC OFF;
GO
USE UAMS_Lab16;
GO
IF DB_NAME() <> 'UAMS_Lab16' SET NOEXEC ON;
GO
-- Reset the demo rows so the script can be repeated
UPDATE Academic.Fee SET Status='Unpaid', PaidDate=NULL
WHERE SemesterID = 2 AND StudentID IN (3,5,6);
GO
/* TEST 1: BEGIN, SAVE, partial ROLLBACK, COMMIT */
SELECT '1 Before' AS Stage, StudentID, Status, PaidDate
FROM Academic.Fee WHERE SemesterID = 2 AND StudentID IN (3,5);

BEGIN TRANSACTION;
    UPDATE Academic.Fee SET Status='Paid', PaidDate=CAST(GETDATE() AS DATE)
    WHERE StudentID = 3 AND SemesterID = 2;

    SAVE TRANSACTION AfterStudent3;

    -- Mistake: student 5 has not actually paid
    UPDATE Academic.Fee SET Status='Paid', PaidDate=CAST(GETDATE() AS DATE)
    WHERE StudentID = 5 AND SemesterID = 2;

    SELECT '2 Before partial rollback' AS Stage, StudentID, Status, PaidDate
    FROM Academic.Fee WHERE SemesterID = 2 AND StudentID IN (3,5);

    ROLLBACK TRANSACTION AfterStudent3;

    SELECT '3 After partial rollback' AS Stage, StudentID, Status, PaidDate
    FROM Academic.Fee WHERE SemesterID = 2 AND StudentID IN (3,5);
COMMIT TRANSACTION;

SELECT '4 After commit' AS Stage, StudentID, Status, PaidDate
FROM Academic.Fee WHERE SemesterID = 2 AND StudentID IN (3,5);
GO
/* TEST 2: complete ROLLBACK */
BEGIN TRANSACTION;
    UPDATE Academic.Fee SET Status='Paid', PaidDate=CAST(GETDATE() AS DATE)
    WHERE StudentID = 6 AND SemesterID = 2;

    SELECT '5 Inside transaction' AS Stage, StudentID, Status
    FROM Academic.Fee WHERE StudentID = 6 AND SemesterID = 2;
ROLLBACK TRANSACTION;

SELECT '6 After full rollback' AS Stage, StudentID, Status
FROM Academic.Fee WHERE StudentID = 6 AND SemesterID = 2;
GO
/* TEST 3: Atomicity and Consistency - one failure cancels everything */
BEGIN TRY
    BEGIN TRANSACTION;
        UPDATE Academic.Fee SET Status='Paid', PaidDate=CAST(GETDATE() AS DATE)
        WHERE StudentID = 6 AND SemesterID = 2;
        -- Violates CK_Fee_Amount
        UPDATE Academic.Fee SET Amount = -1
        WHERE StudentID = 6 AND SemesterID = 2;
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SELECT 'Transaction cancelled' AS TestResult, ERROR_MESSAGE() AS Reason;
END CATCH;

SELECT '7 After failed transaction' AS Stage, StudentID, Status, Amount
FROM Academic.Fee WHERE StudentID = 6 AND SemesterID = 2;
GO
SET NOEXEC OFF;
GO