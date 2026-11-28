import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/radiographs/services/panoramic_radiograph_pdf_service.dart';
import 'package:frontend/features/patients/services/dental_3d_evolution_pdf_service.dart';

void main() {
  test('Generar y guardar ambos PDFs en disco para auditoria criptografica y de texto', () async {
    final scratchDir = Directory('C:/Project/Proyecto_de_tesis_TP1/scratch');
    if (!scratchDir.existsSync()) {
      scratchDir.createSync(recursive: true);
    }

    // 1. Reporte Radiografico Panoramico Oficial
    final panoData = PanoramicReportData(
      studyId: 'RAD-2026-QA-573B3B70',
      patientName: 'Paciente Vinculado QA',
      patientCode: '573B3B70',
      patientDocument: 'DNI 48921045',
      dentistName: 'Dr. Carlos Valdivia QA',
      dentistCop: 'COP 988771',
      clinicName: 'Clínica Dental Controlada QA',
      studyDate: '2026-11-15',
      aiConfidence: 98.4,
      findings: const [
        RadiographicFinding(
          toothFdi: '1.6',
          lesionType: 'Caries Oclusal Profunda',
          location: 'Superficie Oclusal',
          severity: 'Moderada (D2)',
          confidence: 96.2,
        ),
        RadiographicFinding(
          toothFdi: '2.5',
          lesionType: 'Caries Interproximal',
          location: 'Superficie Mesial',
          severity: 'Inicial (D1)',
          confidence: 94.8,
        ),
        RadiographicFinding(
          toothFdi: '3.8',
          lesionType: 'Impactación Dental Mesioangular',
          location: 'Región Retromolar',
          severity: 'Severa (Pell & Gregory II-B)',
          confidence: 99.1,
        ),
        RadiographicFinding(
          toothFdi: '4.8',
          lesionType: 'Impactación Dental Vertical',
          location: 'Región Retromolar',
          severity: 'Moderada (Pell & Gregory I-A)',
          confidence: 97.5,
        ),
      ],
      clinicalConclusions: 'Se confirma presencia de lesiones cariosas en piezas 1.6 y 2.5 compatibles con hallazgos visuales. Terceras molares 3.8 y 4.8 con necesidad de correlación quirúrgica.',
    );

    final panoBytes = await PanoramicRadiographPdfService.generatePanoramicReportPdf(panoData);
    final panoFile = File('C:/Project/Proyecto_de_tesis_TP1/scratch/Reporte_Radiografico_573B3B70.pdf');
    await panoFile.writeAsBytes(panoBytes);

    // 2. Reporte de Evolucion Dental 3D Oficial
    final dentalData = Dental3dReportData(
      planId: 'PLAN-2026-001',
      patientName: 'Paciente Vinculado QA',
      patientCode: '573B3B70',
      patientDocument: 'DNI 48921045',
      dentistName: 'Dr. Carlos Valdivia QA',
      dentistCop: 'COP 988771',
      clinicName: 'Clínica Dental Controlada QA',
      reportDate: '2026-11-15',
      overallProgress: 65.0,
      teethItems: const [
        DentalEvolutionToothItem(
          fdi: '1.6',
          name: 'Primer Molar Superior Derecho',
          initialStage: 'Caries D2 (Oclusal profunda)',
          currentStage: 'Restaurado D0 (Resina fotocurable)',
          status: 'Completado',
          procedure: 'Restauración con Resina Estética',
        ),
        DentalEvolutionToothItem(
          fdi: '2.5',
          name: 'Segundo Premolar Superior Izquierdo',
          initialStage: 'Caries D1 (Mesial incipiente)',
          currentStage: 'En Tratamiento',
          status: 'Programado',
          procedure: 'Restauración Estética Mesio-Oclusal',
        ),
        DentalEvolutionToothItem(
          fdi: '3.8',
          name: 'Tercer Molar Inferior Izquierdo',
          initialStage: 'Impactación Mesioangular II-B',
          currentStage: 'Evaluación Quirúrgica',
          status: 'Programado',
          procedure: 'Odontectomía Compleja de Tercer Molar',
        ),
        DentalEvolutionToothItem(
          fdi: '4.8',
          name: 'Tercer Molar Inferior Derecho',
          initialStage: 'Impactación Vertical I-A',
          currentStage: 'Observación y Control',
          status: 'Control Preventivo',
          procedure: 'Monitoreo Periódico Radiográfico',
        ),
      ],
    );

    final dentalBytes = await Dental3dEvolutionPdfService.generateDental3dReportPdf(dentalData);
    final dentalFile = File('C:/Project/Proyecto_de_tesis_TP1/scratch/Reporte_Evolucion_3D_573B3B70.pdf');
    await dentalFile.writeAsBytes(dentalBytes);

    expect(panoFile.existsSync(), isTrue);
    expect(panoFile.lengthSync(), greaterThan(1000));
    expect(dentalFile.existsSync(), isTrue);
    expect(dentalFile.lengthSync(), greaterThan(1000));
  });
}
