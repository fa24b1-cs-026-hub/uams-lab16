-- UAMS Final Project: database creation
IF DB_ID('UAMS_Lab16') IS NULL
    CREATE DATABASE UAMS_Lab16;
GO

SELECT name FROM sys.databases WHERE name = 'UAMS_Lab16';
GO