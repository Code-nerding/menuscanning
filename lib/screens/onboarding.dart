import "package:flutter/material.dart";
import "package:menuscan/core/theme/hexcolor.dart";
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HexColor("#FE6D00"),
      body: Center(
        child: Text("Onboarding Screen", 
        style: TextStyle(fontSize: 24,
        fontWeight: FontWeight.bold,
        color: HexColor("#FFFFFF"),
        )),
      ),
    );
  }
}