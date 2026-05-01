import 'package:flutter/material.dart';

import 'pages/product_list_page.dart';
import 'repositories/product_repository.dart';

void main() {
  runApp(const MyApp());
}

// [CORREÇÃO — Problema 4]
// Antes: main.dart continha model, lógica HTTP, cache e toda a UI em ~300 linhas.
// Agora: este arquivo é apenas o ponto de entrada do app.
// Cada responsabilidade vive no arquivo correto (veja lib/).
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Catálogo',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: ProductListPage(repository: ProductRepository()),
    );
  }
}
