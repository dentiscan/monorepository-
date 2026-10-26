import 'package:flutter/material.dart';
import 'package:frontend/core/constants/app_colors.dart';

/// Pantalla modal de filtros de pacientes (O-017 · 1984:64815)
class O017PatientFiltersModal extends StatefulWidget {
  final String currentFilter;
  final Function(String) onApply;

  const O017PatientFiltersModal({
    super.key,
    required this.currentFilter,
    required this.onApply,
  });

  static Future<void> show(
    BuildContext context, {
    required String currentFilter,
    required Function(String) onApply,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => O017PatientFiltersModal(
        currentFilter: currentFilter,
        onApply: onApply,
      ),
    );
  }

  @override
  State<O017PatientFiltersModal> createState() => _O017PatientFiltersModalState();
}

class _O017PatientFiltersModalState extends State<O017PatientFiltersModal> {
  late String _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.currentFilter;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.lightBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Filtros de Pacientes',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.lightTextPrimary,
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() => _selected = 'ALL');
                    widget.onApply('ALL');
                    Navigator.pop(context);
                  },
                  child: const Text(
                    'Restablecer',
                    style: TextStyle(
                      color: AppColors.primaryBlue,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Filter options
            _buildOptionTile('ALL', 'Todos los pacientes', Icons.people_alt_outlined),
            _buildOptionTile('A_Z', 'Orden alfabético (A - Z)', Icons.sort_by_alpha),
            _buildOptionTile('RECENT', 'Más recientes vinculados', Icons.access_time),
            _buildOptionTile('ACTIVE', 'Pacientes con citas activas', Icons.event_available),

            const SizedBox(height: 24),

            // Apply button
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () {
                  widget.onApply(_selected);
                  Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                child: const Text(
                  'Aplicar Filtros',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _buildOptionTile(String key, String title, IconData icon) {
    final isSelected = _selected == key;
    return InkWell(
      onTap: () => setState(() => _selected = key),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryBlueLight : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppColors.primaryBlue : AppColors.lightBorder,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: isSelected ? AppColors.primaryBlue : AppColors.lightTextSecondary,
              size: 22,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? AppColors.primaryBlue : AppColors.lightTextPrimary,
                ),
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_circle, color: AppColors.primaryBlue, size: 20),
          ],
        ),
      ),
    );
  }
}
