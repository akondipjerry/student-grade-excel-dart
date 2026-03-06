import 'dart:io';

import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

void main() => runApp(const GradeExcelApp());

/* ──────────────────────────────────────────────────────────────
   OOP REQUIREMENTS (like Kotlin)
   - Interface: Gradable
   - Abstract class: Person
   - Student extends Person implements Gradable
   ────────────────────────────────────────────────────────────── */

/// Interface style in Dart (abstract class works as interface)
abstract class Gradable {
  String calculateGrade();
}

/// Abstract base class
abstract class Person {
  final String name;
  const Person(this.name);

  String display();
}

/// Student: extends Person, implements Gradable
class Student extends Person implements Gradable {
  final double? mark; // nullable

  const Student({required String studentName, required this.mark})
      : super(studentName);

  // Function 1 on model: validation
  bool get isValidMark => mark != null && mark! >= 0 && mark! <= 100;

  // Function 2 on model: formatting
  String get markDisplay => mark == null ? "N/A" : mark!.toStringAsFixed(0);

  @override
  String calculateGrade() {
    final m = mark;
    if (m == null) return "N/A";
    if (m < 0 || m > 100) return "Invalid";
    if (m >= 90) return "A";
    if (m >= 80) return "B";
    if (m >= 70) return "C";
    if (m >= 60) return "D";
    return "F";
  }

  @override
  String display() => "$name | Mark: $markDisplay | Grade: ${calculateGrade()}";
}

/* ──────────────────────────────────────────────────────────────
   Higher-order function (takes a lambda)
   Kotlin style: processStudents(students) { ... }
   ────────────────────────────────────────────────────────────── */
void processStudents(List<Student> students, void Function(Student) action) {
  students.forEach(action); // forEach + lambda
}

/* ──────────────────────────────────────────────────────────────
   mapIndexed equivalent (like Kotlin mapIndexed)
   ────────────────────────────────────────────────────────────── */
extension MapIndexedExt<T> on Iterable<T> {
  Iterable<R> mapIndexed<R>(R Function(int index, T item) f) sync* {
    var i = 0;
    for (final item in this) {
      yield f(i, item);
      i++;
    }
  }
}

/* ──────────────────────────────────────────────────────────────
   APP UI
   ────────────────────────────────────────────────────────────── */

class GradeExcelApp extends StatelessWidget {
  const GradeExcelApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: GradeHome(),
    );
  }
}

class GradeHome extends StatefulWidget {
  const GradeHome({super.key});

  @override
  State<GradeHome> createState() => _GradeHomeState();
}

class _GradeHomeState extends State<GradeHome> {
  List<Student> students = [];
  String status = "Select an Excel (.xlsx) file with columns: Name | Mark";
  String previewText = "";

  /// Pick an Excel file and load students.
  Future<void> pickExcel() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ["xlsx"],
      withData: true,
    );

    if (result == null) return;

    final picked = result.files.single;
    final bytes = picked.bytes;
    final path = picked.path;

    if (bytes == null && path == null) {
      setState(() => status = "Could not read file.");
      return;
    }

    try {
      final fileBytes = bytes ?? await File(path!).readAsBytes();
      final loaded = _readStudentsFromExcel(fileBytes);

      setState(() {
        students = loaded;
        status = "Loaded ${students.length} student(s).";
        previewText = "";
      });
    } catch (e) {
      setState(() => status = "Error reading Excel: $e");
    }
  }

  /// Reads students from the first sheet using your structure:
  /// Column A = Name, Column B = Mark
  /// Header row: Name | Mark
  List<Student> _readStudentsFromExcel(List<int> bytes) {
    final excel = Excel.decodeBytes(bytes);
    if (excel.tables.isEmpty) return [];

    final sheetName = excel.tables.keys.first;
    final sheet = excel.tables[sheetName];
    if (sheet == null) return [];

    final rows = sheet.rows;
    if (rows.isEmpty) return [];

    // Detect header row ("Name", "Mark")
    int startIndex = 0;
    final a0 = rows[0].isNotEmpty ? rows[0][0]?.value : null;
    final b0 = rows[0].length > 1 ? rows[0][1]?.value : null;

    final aStr = (a0?.toString().trim().toLowerCase() ?? "");
    final bStr = (b0?.toString().trim().toLowerCase() ?? "");

    if (aStr == "name" || bStr == "mark" || bStr == "score") {
      startIndex = 1;
    }

    final list = <Student>[];

    for (int i = startIndex; i < rows.length; i++) {
      final row = rows[i];
      if (row.isEmpty) continue;

      final nameVal = row.isNotEmpty ? row[0]?.value : null;
      final markVal = row.length > 1 ? row[1]?.value : null;

      final name = (nameVal?.toString().trim().isNotEmpty ?? false)
          ? nameVal.toString().trim()
          : "Unknown";

      final mark = _toDoubleOrNull(markVal);

      // Skip completely empty lines
      if (name == "Unknown" && mark == null) continue;

      list.add(Student(studentName: name, mark: mark));
    }

    return list;
  }

  double? _toDoubleOrNull(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().trim());
  }

  /// Collection processing demo:
  /// filter valid marks, fold sum, compute average.
  double? _averageValidMarks(List<Student> list) {
    final valid = list.where((s) => s.isValidMark).toList(); // filter + lambda
    if (valid.isEmpty) return null;
    final total = valid.fold<double>(
      0.0,
      (sum, s) => sum + (s.mark ?? 0.0), // fold + lambda
    );
    return total / valid.length;
  }

  /// Output directory rule:
  /// - Linux laptop: ~/Videos
  /// - Android: app documents (then share so you can save to Downloads)
  Future<Directory> _getOutputDirectory() async {
    if (Platform.isLinux) {
      final home = Platform.environment["HOME"] ?? ".";
      final dir = Directory("$home/Videos");
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir;
    }
    return getApplicationDocumentsDirectory();
  }

  /// Writes the graded Excel output file and shares on Android.
  Future<void> generateOutputExcel() async {
    if (students.isEmpty) {
      setState(() => status = "No data loaded. Select an Excel file first.");
      return;
    }

    final avg = _averageValidMarks(students);

    final out = Excel.createExcel();
    final sheet = out["Student Grades"];

    // Header row (excel package requires CellValue types)
    sheet.appendRow([
      TextCellValue("Name"),
      TextCellValue("Mark"),
      TextCellValue("Grade"),
    ]);

    // Data rows using mapIndexed (like Kotlin)
    students.mapIndexed((index, s) {
      sheet.appendRow([
        TextCellValue(s.name),
        s.mark == null ? TextCellValue("N/A") : DoubleCellValue(s.mark!),
        TextCellValue(s.calculateGrade()),
      ]);
      return index;
    }).toList();

    // Optional summary row
    if (avg != null) {
      sheet.appendRow([TextCellValue(""), TextCellValue(""), TextCellValue("")]);
      sheet.appendRow([
        TextCellValue("Average (valid only)"),
        TextCellValue(avg.toStringAsFixed(2)),
        TextCellValue(""),
      ]);
    }

    final outBytes = out.save();
    if (outBytes == null) {
      setState(() => status = "Failed to generate output Excel.");
      return;
    }

    final dir = await _getOutputDirectory();
    final fileName = "students_graded_${DateTime.now().millisecondsSinceEpoch}.xlsx";
    final outFile = File("${dir.path}/$fileName");
    await outFile.writeAsBytes(outBytes, flush: true);

    setState(() => status = "Saved output: ${outFile.path}");
    print("Saved output: ${outFile.path}");

    // Build preview using higher-order function + lambda
    _buildPreview();

    // On Android: Share so user can save to Downloads easily
    if (!Platform.isLinux) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(outFile.path)],
          text: "Graded Excel file (save to Downloads)",
        ),
      );
    }
  }

  /// Uses higher-order function + lambda to create preview text
  void _buildPreview() {
    final lines = <String>[];

    // higher-order + lambda
    processStudents(students, (s) {
      lines.add(s.display());
    });

    final avg = _averageValidMarks(students);
    final avgLine =
        avg == null ? "Average(valid only): N/A" : "Average(valid only): ${avg.toStringAsFixed(2)}";

    setState(() {
      previewText = "${lines.join("\n")}\n\n$avgLine";
    });
  }

  @override
  Widget build(BuildContext context) {
    final avg = _averageValidMarks(students);
    final avgText = avg == null ? "—" : avg.toStringAsFixed(2);

    return Scaffold(
      appBar: AppBar(title: const Text("Excel → Grade → Excel (Dart)")),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ElevatedButton(
              onPressed: pickExcel,
              child: const Text("1) Select input Excel (.xlsx)"),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: generateOutputExcel,
              child: const Text("2) Generate output Excel"),
            ),
            const SizedBox(height: 12),
            Text(status),
            const SizedBox(height: 6),
            Text("Average (valid only): $avgText"),
            const Divider(),

            // Show students list
            Expanded(
              child: ListView.builder(
                itemCount: students.length,
                itemBuilder: (context, i) {
                  final s = students[i];
                  return ListTile(
                    title: Text(s.name),
                    subtitle: Text("Mark: ${s.markDisplay}"),
                    trailing: Text(s.calculateGrade()),
                  );
                },
              ),
            ),

            // Preview area
            if (previewText.isNotEmpty) ...[
              const Divider(),
              SizedBox(
                height: 160,
                child: SingleChildScrollView(
                  child: Text(previewText),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}