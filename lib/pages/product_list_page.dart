import 'package:flutter/material.dart';

import '../models/product.dart';
import '../repositories/product_repository.dart';
import 'product_detail_page.dart';
import 'widgets/skeleton_item.dart';

// [CORREÇÃO — Problema 4]
// Antes: esta página concentrava chamada HTTP, parsing de JSON, controle de
// cache e lógica de apresentação — violando o princípio de responsabilidade única.
// Agora: a página só exibe dados. Toda a lógica de busca e cache fica no
// ProductRepository, recebido via construtor (injeção de dependência).
class ProductListPage extends StatefulWidget {
  final ProductRepository repository;

  const ProductListPage({super.key, required this.repository});

  @override
  State<ProductListPage> createState() => _ProductListPageState();
}

class _ProductListPageState extends State<ProductListPage> {
  bool isLoading = false;
  String? errorMessage;
  List<Product> products = [];

  @override
  void initState() {
    super.initState();
    loadProducts();
  }

  Future<void> loadProducts() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      // [CORREÇÃO — Problema 1] Future.delayed de 2 s REMOVIDO.
      // [CORREÇÃO — Problema 4] Delegação ao repositório — sem HTTP direto na UI.
      final result = await widget.repository.getProducts();
      setState(() => products = result);
    } catch (e) {
      setState(() => errorMessage = 'Falha ao carregar produtos: $e');
    } finally {
      setState(() => isLoading = false);
    }
  }

  Future<void> openDetails(Product product) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProductDetailPage(product: product)),
    );
    // [CORREÇÃO — Problema 2] loadProducts() REMOVIDO daqui.
    // Ao voltar da tela de detalhes, o cache do repositório já tem os dados —
    // nenhuma chamada de rede é feita.
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Catálogo'),
        actions: [
          IconButton(onPressed: loadProducts, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    // [CORREÇÃO — Problema 3]
    // Antes: isLoading bloqueava 100% da tela com CircularProgressIndicator.
    // Agora:
    //   • Sem dados ainda → skeleton (usuário vê a forma dos itens que virão).
    //   • Com dados em cache → lista já visível durante atualização em segundo plano.
    if (isLoading && products.isEmpty) {
      return ListView.separated(
        itemCount: 8,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (_, __) => const SkeletonItem(),
      );
    }

    if (errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: loadProducts,
                child: const Text('Tentar novamente'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      itemCount: products.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final product = products[index];
        return ListTile(
          contentPadding: const EdgeInsets.all(12),
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            // [CORREÇÃO — Problema 5] Image.network com cache em memória nativo do Flutter.
            // O ImageCache do Flutter armazena os thumbnails na sessão sem depender
            // de plugin nativo, garantindo funcionamento em todas as plataformas.
            child: Image.network(
              product.thumbnail,
              width: 72,
              height: 72,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return Container(
                  width: 72,
                  height: 72,
                  color: Colors.grey.shade200,
                );
              },
              errorBuilder: (context, error, stackTrace) => Container(
                width: 72,
                height: 72,
                color: Colors.grey.shade300,
                child: Center(
                  child: Text(
                    product.title.isNotEmpty
                        ? product.title[0].toUpperCase()
                        : '?',
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
          title: Text(
            product.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            '${product.category} • R\$ ${product.price.toStringAsFixed(2)}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => openDetails(product),
        );
      },
    );
  }
}
