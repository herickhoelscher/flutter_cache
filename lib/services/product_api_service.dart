import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/product.dart';

// [CORREÇÃO — Problema 4]
// Antes: a UI (ProductListPage) fazia a chamada HTTP diretamente, misturando
// responsabilidades de infraestrutura com apresentação visual.
// Agora: esta classe é a única responsável por comunicação com a API REST.
// Benefício: isolamento — se a URL ou o formato da resposta mudar, só este
// arquivo precisa ser alterado.
class ProductApiService {
  static const _url = 'https://dummyjson.com/products?limit=30';

  Future<List<Product>> fetchProducts() async {
    final response = await http.get(Uri.parse(_url));

    if (response.statusCode != 200) {
      throw Exception('Erro HTTP ${response.statusCode} ao buscar produtos');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final rawProducts = data['products'] as List<dynamic>;

    return rawProducts
        .map((item) => Product.fromMap(item as Map<String, dynamic>))
        .toList();
  }
}
