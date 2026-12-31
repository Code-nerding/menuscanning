import "package:flutter/material.dart";

class SettingsSreen extends StatefulWidget {
  const SettingsSreen({super.key});

  @override
  State<SettingsSreen> createState() => _SettingsSreenState();
}

class _SettingsSreenState extends State<SettingsSreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          
        ),
        child: Column(
          children: [
            //appBar
            _buildAppBar(context),
            const SizedBox(height: 30,)
            //body

            //bottomNavigationBar
          ],
        ),
      ),
    );
  }
}

Widget _buildAppBar(BuildContext context) {
  return Row();
}
