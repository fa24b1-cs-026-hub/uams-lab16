// UAMS Final Project - Part 8: MongoDB (fictional data)
const u = db.getSiblingDB('uams_lab16');
const show = (title, value) => { print('\n=== ' + title + ' ==='); printjson(value); };

// Safety: never delete collections this script did not create
const used = u.getCollectionNames().filter(n => ['students','sections','activity'].includes(n));
if (used.length > 0 && !u.getCollectionNames().includes('lab16_marker')) {
  print('STOPPED: uams already has collections from other work: ' + used);
  quit(1);
}
u.students.drop(); u.sections.drop(); u.activity.drop();
u.lab16_marker.updateOne({ _id: 'lab16' }, { $set: { created: true } }, { upsert: true });

// 1. insertOne (with nested document and array)
show('insertOne', u.students.insertOne({
  studentId: 1, regNo: 'BCS-001', fullName: 'Ali Raza', program: 'BS Computer Science',
  contact: { email: 'ali.raza@example.com', city: 'Lahore' },
  skills: ['SQL', 'C#']
}));

// 2. insertMany
show('insertMany students', u.students.insertMany([
  { studentId: 2, regNo: 'BCS-002', fullName: 'Sara Khan', program: 'BS Computer Science',
    contact: { email: 'sara.khan@example.com', city: 'Karachi' }, skills: ['Python', 'SQL'] },
  { studentId: 3, regNo: 'BSE-001', fullName: 'Hamza Tariq', program: 'BS Software Engineering',
    contact: { email: 'hamza.tariq@example.com', city: 'Islamabad' }, skills: ['Java'] },
  { studentId: 4, regNo: 'BSE-002', fullName: 'Ayesha Noor', program: 'BS Software Engineering',
    contact: { email: 'ayesha.noor@example.com', city: 'Lahore' }, skills: ['Figma', 'SQL'] }
]));
u.sections.insertMany([
  { sectionId: 1, course: 'Advanced Database Systems', semester: 'Fall 2026', studentIds: [1, 2, 4] },
  { sectionId: 2, course: 'Operating Systems', semester: 'Fall 2026', studentIds: [1, 6] },
  { sectionId: 3, course: 'Software Engineering', semester: 'Fall 2026', studentIds: [2, 3] }
]);
u.activity.insertMany([
  { studentId: 1, action: 'login',  at: new Date('2026-12-20T09:00:00Z') },
  { studentId: 1, action: 'view_result', at: new Date('2026-12-20T09:05:00Z') },
  { studentId: 2, action: 'login',  at: new Date('2026-12-21T10:00:00Z') },
  { studentId: 3, action: 'login',  at: new Date('2026-12-22T11:00:00Z') },
  { studentId: 3, action: 'fee_view', at: new Date('2026-12-22T11:02:00Z') }
]);

// 3. find with filter and projection
show('find', u.students.find(
  { program: 'BS Computer Science' }, { _id: 0, regNo: 1, fullName: 1 }).toArray());

// 4. update and verify
show('updateOne', u.students.updateOne({ studentId: 3 }, { $set: { 'contact.city': 'Rawalpindi' } }));
show('verify update', u.students.findOne({ studentId: 3 }, { _id: 0, fullName: 1, contact: 1 }));

// 5. delete a test document and verify
u.students.insertOne({ studentId: 999, fullName: 'Test Student' });
show('deleteOne', u.students.deleteOne({ studentId: 999 }));
show('verify delete (count of 999)', u.students.countDocuments({ studentId: 999 }));

// 6. nested document query
show('nested: city Lahore', u.students.find(
  { 'contact.city': 'Lahore' }, { _id: 0, fullName: 1, contact: 1 }).toArray());

// 7. array query
show('array: skill SQL', u.students.find(
  { skills: 'SQL' }, { _id: 0, fullName: 1, skills: 1 }).toArray());

// 8. aggregation: activity count per student with name
show('aggregation', u.activity.aggregate([
  { $group: { _id: '$studentId', totalActions: { $sum: 1 } } },
  { $lookup: { from: 'students', localField: '_id', foreignField: 'studentId', as: 'student' } },
  { $unwind: '$student' },
  { $project: { _id: 0, name: '$student.fullName', totalActions: 1 } },
  { $sort: { totalActions: -1, name: 1 } }
]).toArray());

// 9 and 10. explain before and after index
const plan = () => {
  const e = u.activity.find({ studentId: 1 }).sort({ at: -1 }).explain('executionStats');
  return { winningPlan: e.queryPlanner.winningPlan,
           docsExamined: e.executionStats.totalDocsExamined,
           returned: e.executionStats.nReturned };
};
print('\n=== explain BEFORE index ===');
print(EJSON.stringify(plan(), null, 2));
show('createIndex', u.activity.createIndex({ studentId: 1, at: -1 }));
print('\n=== explain AFTER index ===');
print(EJSON.stringify(plan(), null, 2));