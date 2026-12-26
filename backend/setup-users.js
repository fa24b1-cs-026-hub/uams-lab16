// Run once: creates one login for each role with hashed passwords
require('dotenv').config();
const sql = require('mssql');
const bcrypt = require('bcryptjs');

(async () => {
  const pool = await sql.connect({ server: 'localhost', port: 1433, user: 'sa', password: process.env.MSSQL_PASSWORD,
    database: 'UAMS_Lab16', options: { encrypt: true, trustServerCertificate: true } });
  const users = [
    ['admin', process.env.ADMIN_PASSWORD, 'Admin', null, null],
    ['teacher', process.env.TEACHER_PASSWORD, 'Instructor', null, 1],
    ['student', process.env.STUDENT_PASSWORD, 'Student', 1, null]
  ];
  for (const [name, password, role, studentId, instructorId] of users) {
    if (!password) throw new Error('Password for ' + name + ' missing in .env');
    await pool.request()
      .input('name', name).input('hash', await bcrypt.hash(password, 10)).input('role', role)
      .input('sid', sql.Int, studentId).input('iid', sql.Int, instructorId)
      .query(`IF NOT EXISTS (SELECT 1 FROM Academic.AppUser WHERE Username=@name)
        INSERT INTO Academic.AppUser (Username, PasswordHash, Role, StudentID, InstructorID)
        VALUES (@name,@hash,@role,@sid,@iid)`);
    console.log('Ready:', name, '(' + role + ')');
  }
  await pool.close();
})().catch(e => { console.error(e.message); process.exit(1); });