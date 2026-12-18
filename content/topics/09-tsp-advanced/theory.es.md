## Por qué heurísticas

Los métodos exactos dan un recorrido óptimo y una prueba, pero su tiempo puede crecer exponencialmente. Las heurísticas construyen y mejoran recorridos con rapidez, también en instancias muy grandes, pero no dan prueba de optimalidad. Ambos enfoques cooperan: un recorrido heurístico es una cota superior y la primera solución incumbente de Branch & Bound.

## Heurísticas de inserción

Se empieza con un subtour pequeño $T$ y se añade un vértice a la vez. Insertar $k$ entre los vecinos $i$ y $j$ cuesta el desvío $\Delta_{ij}(k)=d_{ik}+d_{kj}-d_{ij}$, que nunca es negativo si se cumple la desigualdad triangular. El lugar de inserción es el de menor desvío. El vértice que se inserta se elige con una regla: aleatoria, más barata, más cercana o más lejana, donde la distancia al subtour es $d(k,T)=\min_{x\in T}d_{kx}$. La inserción más lejana suele dar mejores recorridos que la más cercana, porque los vértices lejanos fijan primero el contorno.

## Envolvente convexa y Christofides

En el plano, los vértices de la envolvente convexa aparecen en un recorrido óptimo en el orden de la envolvente, y un recorrido óptimo no tiene aristas que se cruzan. La heurística de la envolvente parte de ella e inserta los vértices interiores. El algoritmo de Christofides sirve para cualquier costo simétrico con desigualdad triangular: construir un árbol de expansión mínimo, emparejar a costo mínimo los vértices de grado impar, hallar un circuito euleriano en árbol más emparejamiento y saltar los vértices repetidos. El recorrido mide a lo sumo $\frac32$ veces el óptimo, porque el árbol mide a lo sumo $L(\mathrm{OPT})$ y el emparejamiento a lo sumo $\frac12L(\mathrm{OPT})$.

## Búsqueda local y 2-opt

Una vecindad $N(x)$ es el conjunto de soluciones alcanzables con un movimiento pequeño. La búsqueda local pasa a un vecino mejor hasta que no existe ninguno; el resultado es un óptimo local. Para recorridos con costos simétricos la vecindad 2-opt reemplaza dos aristas $(a,b)$ y $(c,d)$ por $(a,c)$ y $(b,d)$ e invierte el tramo intermedio. La ganancia es $d_{ab}+d_{cd}-d_{ac}-d_{bd}$. Una pasada por todos los pares cuesta $O(n^2)$; 3-opt reconecta tres aristas y cuesta $O(n^3)$ por pasada.

## Leer el resultado

Un recorrido heurístico $T$ solo da $z^*\le L(T)$. Para juzgar su calidad se compara con una cota inferior independiente (por ejemplo un 1-árbol) o con la garantía demostrada. En la práctica se construye un recorrido y luego se mejora con búsqueda local.
