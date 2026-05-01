# Análise e Evolução — Flutter Cache

---

## Estrutura do projeto evoluído

```
lib/
├── main.dart                          ← entrada do app (MyApp)
├── models/
│   └── product.dart                   ← modelo de dados
├── services/
│   └── product_api_service.dart       ← chamadas HTTP
├── repositories/
│   └── product_repository.dart        ← cache em memória + decisão de origem
└── pages/
    ├── product_list_page.dart         ← tela da lista
    ├── product_detail_page.dart       ← tela de detalhes
    └── widgets/
        └── skeleton_item.dart         ← widget de loading animado
```

---

## Problema 1 — Latência artificial

### Descrição do problema

O método `loadProducts()` da `_ProductListPageState` forçava uma pausa de 2 segundos antes de qualquer requisição, independentemente da velocidade real da rede:

```dart
// original — lib/main.dart
await Future.delayed(const Duration(seconds: 2));
```

Essa linha somava 2 segundos a **cada** abertura do app e a **cada** atualização manual — mesmo numa rede rápida.

### Mudança realizada

A linha foi removida. O tempo de resposta agora reflete exclusivamente a latência real da rede e do servidor.

### Justificativa técnica

Latência percebida é um dos principais fatores de abandono de aplicativo. Estudos do Google apontam que a probabilidade de abandono aumenta 32 % quando o tempo de carregamento passa de 1 s para 3 s. Eliminar esperas artificiais é o passo mais simples e de maior impacto imediato na experiência do usuário.

---

## Problema 2 — Recarga desnecessária ao voltar da tela de detalhes

### Descrição do problema

O método `openDetails()` chamava `loadProducts()` assim que o usuário voltava da tela de detalhes:

```dart
// original — lib/main.dart
Future<void> openDetails(Product product) async {
  await Navigator.push(...);
  await loadProducts(); // nova requisição sem motivo
}
```

Como `loadProducts()` incluía o `Future.delayed` de 2 s mais a chamada HTTP, **cada visita a um produto custava mais de 2 segundos extras** ao retornar para a lista, sem que nenhum dado novo tivesse chegado.

### Mudança realizada

A chamada `await loadProducts()` foi removida do `openDetails()`. No lugar dela, o `ProductRepository` mantém um cache em memória com TTL (Time To Live) de 1 hora. Ao voltar da tela de detalhes, o repositório devolve os dados já armazenados sem nenhum tráfego de rede.

```dart
// evoluído — lib/repositories/product_repository.dart
Future<List<Product>> getProducts() async {
  if (_isCacheValid) {
    return _cachedProducts!; // retorno imediato, sem rede
  }
  final products = await _api.fetchProducts();
  _cachedProducts = products;
  _cacheTime = DateTime.now();
  return products;
}
```

### Justificativa técnica

Cache em memória é a estratégia de menor latência possível: o dado já está no processo, sem I/O de disco ou rede. O TTL de 1 hora é um equilíbrio adequado para um catálogo de produtos, que raramente muda com alta frequência. O padrão Singleton garante que a mesma instância do repositório — e portanto o mesmo cache — é compartilhada durante toda a sessão, independentemente de quantas telas são empilhadas no Navigator.

---

## Problema 3 — Loading bloqueava a tela inteira

### Descrição do problema

Durante qualquer carregamento, um `CircularProgressIndicator` ocupava 100 % da tela:

```dart
// original — lib/main.dart
if (isLoading) {
  return const Center(child: CircularProgressIndicator());
}
```

O usuário ficava diante de uma tela em branco sem nenhuma informação sobre o que estava carregando, por quanto tempo, ou quantos itens apareceriam.

### Mudança realizada

Implementado **skeleton loading** por meio do widget `SkeletonItem` (`lib/pages/widgets/skeleton_item.dart`). São exibidos 8 blocos animados com a forma exata de um item real da lista (miniatura quadrada + duas linhas de texto). O comportamento é diferenciado conforme o estado:

- **Sem cache + carregando** → exibe os skeletons.
- **Com cache + carregando** (refresh manual) → a lista real já aparece; a atualização ocorre silenciosamente em segundo plano.

```dart
// evoluído — lib/pages/product_list_page.dart
if (isLoading && products.isEmpty) {
  return ListView.separated(
    itemCount: 8,
    separatorBuilder: (_, __) => const Divider(height: 1),
    itemBuilder: (_, __) => const SkeletonItem(),
  );
}
```

### Justificativa técnica

Skeleton loading reduz a percepção de espera porque o cérebro humano processa movimento e forma antes de conteúdo. Ver a estrutura da lista — mesmo sem dados — confirma ao usuário que o app está respondendo e que itens estão a caminho. Essa técnica é amplamente usada por aplicativos de alto tráfego (LinkedIn, YouTube, Facebook) exatamente por diminuir a taxa de abandono em carregamentos iniciais. A distinção entre "sem cache" e "com cache" evita ainda que um refresh manual cause pisca-pisca na tela.

---

## Problema 4 — UI acessava a API diretamente

### Descrição do problema

Todo o código — chamada HTTP, decodificação de JSON, tratamento de erro e controle de estado de tela — estava concentrado em `_ProductListPageState` dentro de `main.dart`:

```dart
// original — lib/main.dart (tudo junto)
final response = await http.get(Uri.parse('https://dummyjson.com/products?limit=30'));
final data = jsonDecode(response.body) as Map<String, dynamic>;
final rawProducts = data['products'] as List<dynamic>;
```

Isso violava o **princípio da responsabilidade única**: uma única classe cuidava de rede, parsing, cache e renderização. Qualquer mudança na API (URL, formato do JSON, autenticação) exigiria editar a mesma classe que cuida da interface gráfica.

### Mudança realizada

O código foi separado em três camadas independentes:

| Arquivo | Responsabilidade |
|---|---|
| `services/product_api_service.dart` | Única classe que faz chamadas HTTP e parseia JSON |
| `repositories/product_repository.dart` | Decide se os dados vêm do cache ou da rede; gerencia o TTL |
| `pages/product_list_page.dart` | Chama `repository.getProducts()` e exibe o resultado |

A `ProductListPage` recebe o repositório via construtor (**injeção de dependência**), o que permite substituir a implementação real por uma falsa em testes sem alterar nada na tela.

### Justificativa técnica

A separação de responsabilidades (princípio SRP do SOLID) reduz o acoplamento entre camadas. Em termos práticos: se a API trocar de endpoint ou passar a exigir autenticação, apenas `ProductApiService` muda. Se a política de cache mudar, apenas `ProductRepository` muda. A UI nunca precisa ser tocada. Isso reduz o risco de regressão e facilita manutenção e testes.

---

## Problema 5 — Imagens sem cache

### Descrição do problema

As imagens eram carregadas com `Image.network` sem nenhuma estratégia de cache:

```dart
// original — lib/main.dart
Image.network(product.thumbnail) // sem cache, sem placeholder
```

Ao rolar a lista para baixo e depois para cima, as imagens já exibidas eram baixadas novamente do servidor. O mesmo ocorria ao paginar a galeria na tela de detalhes. Além disso, durante o download não havia placeholder, deixando espaço vazio na tela.

### Mudança realizada

`Image.network` foi substituído por `CachedNetworkImage` (pacote `cached_network_image: ^3.3.1`) em dois pontos:

- Miniaturas na lista (`product_list_page.dart`)
- Galeria de imagens na tela de detalhes (`product_detail_page.dart`)

Um placeholder cinza é exibido enquanto a imagem carrega pela primeira vez.

```dart
// evoluído — lib/pages/product_list_page.dart
CachedNetworkImage(
  imageUrl: product.thumbnail,
  width: 72,
  height: 72,
  fit: BoxFit.cover,
  placeholder: (context, url) => Container(color: Colors.grey.shade200),
  errorWidget: (context, url, error) => const Icon(Icons.broken_image),
)
```

### Justificativa técnica

`CachedNetworkImage` armazena as imagens em disco após o primeiro download. Nas exibições seguintes — rolagem, retorno à tela, reinício do app — a imagem é lida do armazenamento local, sem tráfego de rede. Isso reduz consumo de dados, elimina re-downloads desnecessários e melhora a fluidez da lista, pois ler do disco é ordens de magnitude mais rápido do que uma requisição HTTP.

---

## Resultado

| | Antes | Depois |
|---|---|---|
| Abertura do app | ~2 s (atraso artificial + rede) | Só latência real da rede |
| Volta da tela de detalhes | ~2 s (nova requisição) | Instantâneo (cache em memória) |
| Loading inicial | Tela bloqueada (spinner) | Skeleton loading animado |
| Imagens ao rolar | Recarregadas do servidor sempre | Cache em disco após 1º download |
| Arquitetura | Tudo em `main.dart` (~300 linhas) | 7 arquivos, camadas separadas |
| Acoplamento UI/API | Alto (HTTP direto na tela) | Zero (UI só fala com o repositório) |
