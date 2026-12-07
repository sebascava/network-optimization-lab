## El problema

Encontrar el recorrido cerrado más corto que visita cada vértice exactamente una vez (circuito hamiltoniano). A diferencia del ruteo por arcos, importan los vértices. No se conoce un algoritmo polinomial: el problema es NP-difícil, y con costos simétricos hay $\frac{(n-1)!}{2}$ recorridos.

## Modelo entero y subtours

La variable binaria $x_{ij}$ vale 1 si el recorrido va directamente de $i$ a $j$.

$$
\begin{aligned}
\min\ & \sum_{i \in V} \sum_{j \in V} c_{ij}\, x_{ij} \\
\text{s.t.}\ & \sum_{i \in V} x_{ij} = 1 && \forall j \in V \\
& \sum_{i \in V} x_{ji} = 1 && \forall j \in V \\
& u_i - u_j + n\, x_{ij} \le n - 1 && \forall i, j \in V \setminus \{1\},\ i \ne j \\
& 1 \le u_i \le n - 1 && \forall i \in V \setminus \{1\} \\
& x_{ij} \in \{0,1\} && \forall i, j \in V,\ i \ne j
\end{aligned}
$$

Sin las restricciones de posición el modelo es un problema de asignación y permite subtours. Si $x_{ij} = 1$ la restricción obliga $u_j \ge u_i + 1$; si $x_{ij} = 0$ nunca restringe. Un ciclo sin el depósito necesitaría posiciones siempre crecientes. También sirve una restricción por subconjunto de vértices, pero son exponencialmente muchas.

## Cotas inferiores

Al quitar una arista de un recorrido queda un árbol de expansión, así que el árbol de expansión mínimo es una cota inferior. El 1-árbol mínimo para $s$ tiene $n$ aristas y suele ser más ajustado. Cada $s$ da una cota válida; la mejor es el máximo.

## Cotas superiores

Todo recorrido factible es una cota superior. El vecino más cercano construye uno rápidamente pero no garantiza optimalidad.

## Branch & Bound

Se divide el conjunto de recorridos, se acota cada parte con una relajación y se descartan las partes con $\mathrm{LB} \ge \mathrm{UB}$. Con 1-árboles se ramifica sobre una arista de un vértice de grado mayor que 2. La regla de grado y la regla de subtour fijan más variables sin perder recorridos. Un mejor primer recorrido, cotas más ajustadas y un buen orden de búsqueda reducen el árbol.
