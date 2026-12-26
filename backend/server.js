// UAMS backend: Express + SQL Server (main data) + MongoDB (activity logs)
require('dotenv').config();
const express = require('express');
const cors = require('cors');
const sql = require('mssql');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const { MongoClient } = require('mongodb');

const app = express();
app.use(cors(), express.json(), express.static('public'));
let pool, activity;

// Parameterized query helper (prevents SQL injection)
async function query(text, params = {}, source = pool) {
  const request = source.request();
  for (const [k, v] of Object.entries(params)) request.input(k, v ?? null);
  return (await request.query(text)).recordset || [];
}
const log = (user, action) =>
  activity.insertOne({ userId: user.id, role: user.role, action, at: new Date() })
    .catch(e => console.error('Log failed:', e.message));
const fail = (status, message) => Object.assign(new Error(message), { status });

// Login and roles
app.post('/api/login', async (req, res) => {
  const { username, password } = req.body || {};
  const [u] = await query('SELECT UserID, Username, PasswordHash, Role, StudentID, InstructorID FROM Academic.AppUser WHERE Username=@username', { username });
  if (!u || !(await bcrypt.compare(String(password || ''), u.PasswordHash))) throw fail(401, 'Wrong username or password');
  const user = { id: u.UserID, name: u.Username, role: u.Role, studentId: u.StudentID, instructorId: u.InstructorID };
  await log(user, 'login');
  res.json({ token: jwt.sign(user, process.env.JWT_SECRET, { expiresIn: '8h' }), user });
});
const allow = (...roles) => (req, res, next) => {
  try { req.user = jwt.verify((req.headers.authorization || '').replace('Bearer ', ''), process.env.JWT_SECRET); }
  catch { return res.status(401).json({ error: 'Please log in' }); }
  if (roles.length && !roles.includes(req.user.role)) return res.status(403).json({ error: 'Not allowed' });
  next();
};
const admin = allow('Admin');
const own = u => ({ sid: u.studentId, iid: u.instructorId });

// Simple read lists
const lists = {
  departments: 'SELECT DepartmentID, DeptCode, DeptName FROM Academic.Department',
  programs: 'SELECT ProgramID, ProgramName FROM Academic.Program',
  semesters: 'SELECT SemesterID, SemesterName FROM Academic.Semester',
  instructors: 'SELECT i.InstructorID, i.FullName, i.Email, d.DeptName AS Department FROM Academic.Instructor i JOIN Academic.Department d ON d.DepartmentID=i.DepartmentID',
  courses: 'SELECT c.CourseID, c.CourseCode, c.CourseName, c.CreditHours, d.DeptName AS Department FROM Academic.Course c JOIN Academic.Department d ON d.DepartmentID=c.DepartmentID'
};
for (const [name, text] of Object.entries(lists))
  app.get('/api/' + name, allow(), async (req, res) => res.json(await query(text)));

app.get('/api/dashboard', admin, async (req, res) => {
  const [row] = await query(`SELECT (SELECT COUNT(*) FROM Academic.Student) AS students,
    (SELECT COUNT(*) FROM Academic.Course) AS courses, (SELECT COUNT(*) FROM Academic.Section) AS sections,
    (SELECT COUNT(*) FROM Academic.Enrollment WHERE Status='Enrolled') AS enrollments,
    (SELECT COUNT(*) FROM Academic.Fee WHERE Status='Unpaid') AS unpaidFees`);
  res.json(row);
});

// Students, courses, sections
app.get('/api/students', admin, async (req, res) => res.json(await query(
  `SELECT s.StudentID, s.RegNo, s.FullName, s.Email, p.ProgramName FROM Academic.Student s
   JOIN Academic.Program p ON p.ProgramID=s.ProgramID ORDER BY s.RegNo`)));
app.post('/api/students', admin, async (req, res) => {
  const { programId, regNo, fullName, email, dateOfBirth } = req.body;
  await query(`INSERT INTO Academic.Student (ProgramID, RegNo, FullName, Email, DateOfBirth)
    VALUES (@programId,@regNo,@fullName,@email,@dateOfBirth)`, { programId, regNo, fullName, email, dateOfBirth });
  await log(req.user, 'add_student');
  res.status(201).json({ ok: true });
});
app.post('/api/courses', admin, async (req, res) => {
  const { departmentId, courseCode, courseName, creditHours } = req.body;
  await query(`INSERT INTO Academic.Course (DepartmentID, CourseCode, CourseName, CreditHours)
    VALUES (@departmentId,@courseCode,@courseName,@creditHours)`, { departmentId, courseCode, courseName, creditHours });
  res.status(201).json({ ok: true });
});
app.get('/api/sections', allow(), async (req, res) => res.json(await query(
  `SELECT sec.SectionID, c.CourseCode, c.CourseName, sec.SectionName, sm.SemesterName, i.FullName AS Instructor, sec.Capacity,
   (SELECT COUNT(*) FROM Academic.Enrollment e WHERE e.SectionID=sec.SectionID AND e.Status='Enrolled') AS Enrolled
   FROM Academic.Section sec JOIN Academic.Course c ON c.CourseID=sec.CourseID
   JOIN Academic.Semester sm ON sm.SemesterID=sec.SemesterID
   LEFT JOIN Academic.Instructor i ON i.InstructorID=sec.InstructorID
   WHERE @iid IS NULL OR sec.InstructorID=@iid`, { iid: req.user.instructorId })));
app.post('/api/sections', admin, async (req, res) => {
  const { courseId, semesterId, instructorId, sectionName, capacity } = req.body;
  await query(`INSERT INTO Academic.Section (CourseID, SemesterID, InstructorID, SectionName, Capacity)
    VALUES (@courseId,@semesterId,@instructorId,@sectionName,@capacity)`, { courseId, semesterId, instructorId, sectionName, capacity });
  res.status(201).json({ ok: true });
});

// Enrollments (transaction with capacity check)
app.get('/api/enrollments', allow(), async (req, res) => res.json(await query(
  `SELECT v.EnrollmentID, v.RegNo, v.FullName, v.CourseCode, v.CourseName, v.SectionName, v.SemesterName, v.Status
   FROM Academic.vw_EnrollmentDetails v JOIN Academic.Enrollment e ON e.EnrollmentID=v.EnrollmentID
   JOIN Academic.Section sec ON sec.SectionID=e.SectionID
   WHERE (@sid IS NULL OR v.StudentID=@sid) AND (@iid IS NULL OR sec.InstructorID=@iid)`, own(req.user))));
app.post('/api/enrollments', admin, async (req, res) => {
  const { studentId, sectionId } = req.body;
  const tx = new sql.Transaction(pool);
  await tx.begin(sql.ISOLATION_LEVEL.SERIALIZABLE);
  try {
    const [s] = await query(`SELECT Capacity, (SELECT COUNT(*) FROM Academic.Enrollment WITH (UPDLOCK, HOLDLOCK)
      WHERE SectionID=@sectionId AND Status='Enrolled') AS Total FROM Academic.Section WHERE SectionID=@sectionId`, { sectionId }, tx);
    if (!s) throw fail(404, 'Section not found');
    if (s.Total >= s.Capacity) throw fail(400, 'Section is full');
    await query('INSERT INTO Academic.Enrollment (StudentID, SectionID) VALUES (@studentId,@sectionId)', { studentId, sectionId }, tx);
    await tx.commit();
  } catch (e) {
    await tx.rollback().catch(() => {});
    throw e;
  }
  await log(req.user, 'enroll_student');
  res.status(201).json({ ok: true });
});

// Fees
app.get('/api/fees', allow('Admin', 'Student'), async (req, res) => res.json(await query(
  `SELECT f.FeeID, s.RegNo, s.FullName, sm.SemesterName, f.Amount, f.DueDate, f.PaidDate, f.Status
   FROM Academic.Fee f JOIN Academic.Student s ON s.StudentID=f.StudentID
   JOIN Academic.Semester sm ON sm.SemesterID=f.SemesterID WHERE @sid IS NULL OR f.StudentID=@sid`, { sid: req.user.studentId })));
app.patch('/api/fees/:id/pay', admin, async (req, res) => {
  await query(`UPDATE Academic.Fee SET Status='Paid', PaidDate=CAST(GETDATE() AS DATE)
    WHERE FeeID=@id AND Status='Unpaid'`, { id: req.params.id });
  await log(req.user, 'fee_paid');
  res.json({ ok: true });
});

// Assessments and results
app.get('/api/assessments', allow('Admin', 'Instructor'), async (req, res) => res.json(await query(
  `SELECT a.AssessmentID, a.SectionID, a.Title, a.MaxMarks FROM Academic.Assessment a
   JOIN Academic.Section s ON s.SectionID=a.SectionID WHERE @iid IS NULL OR s.InstructorID=@iid`, { iid: req.user.instructorId })));
app.get('/api/results', allow(), async (req, res) => res.json(await query(
  `SELECT r.EnrollmentID, r.AssessmentID, st.RegNo, st.FullName, c.CourseName, a.Title, r.ObtainedMarks, a.MaxMarks
   FROM Academic.Result r JOIN Academic.Assessment a ON a.AssessmentID=r.AssessmentID
   JOIN Academic.Enrollment e ON e.EnrollmentID=r.EnrollmentID
   JOIN Academic.Student st ON st.StudentID=e.StudentID
   JOIN Academic.Section s ON s.SectionID=a.SectionID JOIN Academic.Course c ON c.CourseID=s.CourseID
   WHERE (@sid IS NULL OR e.StudentID=@sid) AND (@iid IS NULL OR s.InstructorID=@iid)`, own(req.user))));
app.post('/api/results', allow('Admin', 'Instructor'), async (req, res) => {
  const p = { enrollmentId: req.body.enrollmentId, assessmentId: req.body.assessmentId, marks: Number(req.body.marks), iid: req.user.instructorId };
  const [ok] = await query(`SELECT 1 AS ok FROM Academic.Assessment a JOIN Academic.Section s ON s.SectionID=a.SectionID
    WHERE a.AssessmentID=@assessmentId AND (@iid IS NULL OR s.InstructorID=@iid)`, p);
  if (!ok) throw fail(403, 'Not your assessment');
  await query(`UPDATE Academic.Result SET ObtainedMarks=@marks WHERE EnrollmentID=@enrollmentId AND AssessmentID=@assessmentId;
    IF @@ROWCOUNT=0 INSERT INTO Academic.Result (EnrollmentID, AssessmentID, ObtainedMarks)
    VALUES (@enrollmentId,@assessmentId,@marks)`, p);
  await log(req.user, 'save_result');
  res.json({ ok: true });
});

// Extra admin actions: users, instructors, capacity, drop enrollment
app.get('/api/users', admin, async (req, res) => res.json(await query(
  'SELECT UserID, Username, Role, StudentID, InstructorID FROM Academic.AppUser ORDER BY UserID')));
app.post('/api/users', admin, async (req, res) => {
  const { username, password, role, personId } = req.body;
  if (!username || String(password || '').length < 8) throw fail(400, 'Username and password (8+ characters) required');
  await query(`INSERT INTO Academic.AppUser (Username, PasswordHash, Role, StudentID, InstructorID)
    VALUES (@username,@hash,@role,@sid,@iid)`, { username, hash: await bcrypt.hash(String(password), 10), role,
    sid: role === 'Student' ? personId : null, iid: role === 'Instructor' ? personId : null });
  await log(req.user, 'add_user');
  res.status(201).json({ ok: true });
});
app.post('/api/instructors', admin, async (req, res) => {
  const { departmentId, fullName, email } = req.body;
  await query('INSERT INTO Academic.Instructor (DepartmentID, FullName, Email) VALUES (@departmentId,@fullName,@email)',
    { departmentId, fullName, email });
  res.status(201).json({ ok: true });
});
app.patch('/api/sections/:id/capacity', admin, async (req, res) => {
  const [row] = await query(`UPDATE Academic.Section SET Capacity=@capacity OUTPUT inserted.SectionID
    WHERE SectionID=@id AND @capacity >= (SELECT COUNT(*) FROM Academic.Enrollment WHERE SectionID=@id AND Status='Enrolled')`,
    { id: req.params.id, capacity: Number(req.body.capacity) });
  if (!row) throw fail(400, 'Capacity cannot be less than enrolled students');
  res.json({ ok: true });
});
app.patch('/api/enrollments/:id/drop', admin, async (req, res) => {
  await query("UPDATE Academic.Enrollment SET Status='Dropped' WHERE EnrollmentID=@id AND Status='Enrolled'", { id: req.params.id });
  await log(req.user, 'drop_enrollment');
  res.json({ ok: true });
});

app.get('/api/activity', admin, async (req, res) =>
  res.json(await activity.find({ userId: { $exists: true } }, { projection: { _id: 0 } }).sort({ at: -1 }).limit(20).toArray()));

// Attendance
app.get('/api/attendance', allow(), async (req, res) => res.json(await query(
  `SELECT st.RegNo, st.FullName, c.CourseName, COUNT(*) AS Classes,
   SUM(CASE WHEN a.Status IN ('Present','Late') THEN 1 ELSE 0 END) AS Attended,
   CAST(100.0*SUM(CASE WHEN a.Status IN ('Present','Late') THEN 1 ELSE 0 END)/COUNT(*) AS DECIMAL(5,1)) AS Percentage
   FROM Academic.Attendance a JOIN Academic.Enrollment e ON e.EnrollmentID=a.EnrollmentID
   JOIN Academic.Student st ON st.StudentID=e.StudentID JOIN Academic.Section s ON s.SectionID=e.SectionID
   JOIN Academic.Course c ON c.CourseID=s.CourseID
   WHERE (@sid IS NULL OR e.StudentID=@sid) AND (@iid IS NULL OR s.InstructorID=@iid)
   GROUP BY st.RegNo, st.FullName, c.CourseName`, own(req.user))));
app.post('/api/attendance', allow('Admin', 'Instructor'), async (req, res) => {
  const { enrollmentId, classDate, status } = req.body;
  const p = { enrollmentId, classDate, status, iid: req.user.instructorId };
  const [ok] = await query(`SELECT 1 AS ok FROM Academic.Enrollment e JOIN Academic.Section s ON s.SectionID=e.SectionID
    WHERE e.EnrollmentID=@enrollmentId AND e.Status='Enrolled' AND (@iid IS NULL OR s.InstructorID=@iid)`, p);
  if (!ok) throw fail(403, 'Not your student');
  await query(`UPDATE Academic.Attendance SET Status=@status WHERE EnrollmentID=@enrollmentId AND ClassDate=@classDate;
    IF @@ROWCOUNT=0 INSERT INTO Academic.Attendance (EnrollmentID, ClassDate, Status)
    VALUES (@enrollmentId,@classDate,@status)`, p);
  await log(req.user, 'mark_attendance');
  res.json({ ok: true });
});

// New assessment
app.post('/api/assessments', allow('Admin', 'Instructor'), async (req, res) => {
  const { sectionId, title, type, maxMarks, weightage } = req.body;
  const p = { sectionId, title, type, maxMarks, weightage, iid: req.user.instructorId };
  const [ok] = await query('SELECT 1 AS ok FROM Academic.Section WHERE SectionID=@sectionId AND (@iid IS NULL OR InstructorID=@iid)', p);
  if (!ok) throw fail(403, 'Not your section');
  await query(`INSERT INTO Academic.Assessment (SectionID, Title, AssessmentType, MaxMarks, Weightage)
    VALUES (@sectionId,@title,@type,@maxMarks,@weightage)`, p);
  await log(req.user, 'add_assessment');
  res.status(201).json({ ok: true });
});

// Error handler
app.use((err, req, res, next) => {
  console.error(err.message);
  const dbErrors = { 2627: 'This record already exists', 2601: 'This record already exists',
    547: 'Invalid value or related record missing', 515: 'A required field is missing', 50001: err.message };
  const message = err.status ? err.message : dbErrors[err.number];
  res.status(err.status || (message ? 400 : 500)).json({ error: message || 'Server error' });
});

(async () => {
  if (!process.env.JWT_SECRET) throw new Error('JWT_SECRET missing in .env');
  pool = await sql.connect({ server: 'localhost', port: 1433, user: 'sa', password: process.env.MSSQL_PASSWORD,
    database: 'UAMS_Lab16', options: { encrypt: true, trustServerCertificate: true } });
  const mongo = await MongoClient.connect('mongodb://127.0.0.1:27017');
  activity = mongo.db('uams_lab16').collection('activity');
  app.listen(3000, () => console.log('UAMS backend running on http://localhost:3000'));
})().catch(e => { console.error('Start failed:', e.message); process.exit(1); });