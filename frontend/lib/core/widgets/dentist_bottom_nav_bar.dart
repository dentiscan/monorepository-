import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';

/// Barra de navegación inferior persistente de 5 módulos para el odontólogo
/// Cumple con la composición de Figma (EXPORTACIONES 1984:49495 y 1984:64502)
class DentistBottomNavBar extends StatelessWidget {
  final int currentIndex;

  const DentistBottomNavBar({
    super.key,
    required this.currentIndex,
  });

  void _onItemTapped(BuildContext context, int index) {
    if (index == currentIndex) return;

    try {
      switch (index) {
        case 0:
          context.go('/dashboard');
          break;
        case 1:
          context.push('/appointments');
          break;
        case 2:
          context.push('/patients');
          break;
        case 3:
          context.push('/finances');
          break;
        case 4:
          context.push('/settings');
          break;
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final navBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final borderCol = isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder;
    final selectedCol = isDark ? AppColors.figmaCyanAccent : AppColors.primaryBlue;
    final unselectedCol = isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary;

    return Container(
      decoration: BoxDecoration(
        color: navBg,
        border: Border(
          top: BorderSide(color: borderCol, width: 1.0),
        ),
      ),
      child: BottomNavigationBar(
        currentIndex: currentIndex,
        onTap: (index) => _onItemTapped(context, index),
        type: BottomNavigationBarType.fixed,
        backgroundColor: navBg,
        elevation: 0,
        selectedItemColor: selectedCol,
        unselectedItemColor: unselectedCol,
        selectedLabelStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          height: 1.5,
        ),
        unselectedLabelStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          height: 1.5,
        ),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Inicio',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_today_outlined),
            activeIcon: Icon(Icons.calendar_today),
            label: 'Agenda',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.people_outline),
            activeIcon: Icon(Icons.people),
            label: 'Pacientes',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.credit_card_outlined),
            activeIcon: Icon(Icons.credit_card),
            label: 'Pagos',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings_outlined),
            activeIcon: Icon(Icons.settings),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
}
