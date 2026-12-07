## Las redes como modelos

Un mapa de metro, un sistema de carreteras o una red de tuberías pueden modelarse como una **red**
$N = (V, E)$: vértices (estaciones, cruces, hogares) y aristas (conexiones). Una arista no dirigida se escribe
$(i, j)$ y puede usarse en ambos sentidos; un **arco** dirigido $[i, j]$ va de $i$ a $j$ (calles de un solo
sentido). Una red **ponderada** $N = (V, E, D)$ asigna una longitud, un tiempo o un costo $d_{ij}$ a cada arista;
los pesos suelen cumplir la **desigualdad triangular** $d_{ik} \le d_{ij} + d_{jk}$.

## Grados, recorridos y componentes

El **grado** $\deg(i)$ cuenta las aristas en el vértice $i$. Cada arista tiene dos extremos, así que

$$
\sum_{i \in V} \deg(i) = 2m ,
$$

y el número de vértices de grado impar siempre es par. En una red dirigida, $P(i)$ son los predecesores y
$\mathrm{Su}(i)$ los sucesores de $i$; $\deg^-(i) = |P(i)|$ y $\deg^+(i) = |\mathrm{Su}(i)|$, y ambas sumas valen $m$.
Una red **completa** tiene una arista entre cada par: $m = \tfrac{1}{2} n (n - 1)$.

- Un **recorrido** (*walk*) es una secuencia de vértices unidos por aristas; los vértices pueden repetirse.
- Un **camino** es un recorrido sin vértices repetidos.
- Un **ciclo** es un recorrido que empieza y termina en el mismo vértice.

Una red es **conexa** si cada par de vértices está unido por un camino; sus partes conexas maximales son las
**componentes**. En redes dirigidas, una componente fuerte está conectada por caminos dirigidos en ambos sentidos,
una componente débil solo cuando se ignoran los sentidos. Una red **bipartita** divide sus vértices en dos grupos
con aristas solo entre los grupos, por ejemplo proveedores y clientes.

## Árboles y árboles de expansión

Un **árbol** es conexo y acíclico. En una red con $n$ vértices, dos cualesquiera de las propiedades *conexo*,
*acíclico*, *$n - 1$ aristas* implican la tercera. Un bosque con $k$ árboles tiene $n - k$ aristas; un vértice de
grado 1 es una **hoja**.

Un **árbol de expansión** contiene todos los vértices de la red. Entre todos los árboles de expansión, un **árbol
de expansión mínima (MST)** tiene el menor peso total. Responde preguntas como: ¿qué cables o tuberías conectan
todos los hogares con una planta con la mínima inversión?

## Kruskal y Prim

**Kruskal** ordena todas las aristas por peso y las añade una por una, descartando cada arista que cerraría un
ciclo, hasta elegir $n - 1$ aristas. Durante el algoritmo las aristas elegidas forman un bosque cuyos árboles se
van uniendo.

**Prim** hace crecer un único árbol. Empieza en un vértice (o en la arista más barata) y añade repetidamente la
arista más barata que conecta un vértice del árbol con uno fuera del árbol, hasta alcanzar todos los vértices. Los
pesos en el orden de Prim no tienen por qué ser crecientes, porque una arista solo pasa a ser candidata cuando uno
de sus extremos está en el árbol.

Ambos son voraces y ambos son exactos. La razón es la **propiedad del corte**: para cualquier división de los
vértices en dos grupos, la arista más barata que cruza entre ellos pertenece a algún MST. Si todos los pesos son
distintos, el MST es único; con empates puede haber varios MST, todos con el mismo peso, y todos son óptimos.
