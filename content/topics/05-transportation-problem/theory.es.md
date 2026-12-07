## El problema de transporte

Un bien homogéneo (autos, grava, palés, bicicletas) está disponible en proveedores $k \in S$ en cantidades $a_k$ y
lo necesitan demandantes $i \in T$ en cantidades $b_i$. Enviar una unidad de $k$ a $i$ cuesta $c_{ki}$. La red es
bipartita: los arcos solo van de proveedores a demandantes. Se deciden las cantidades $x_{ki} \ge 0$:

$$
\begin{aligned}
\min\ & \sum_{k \in S} \sum_{i \in T} c_{ki}\, x_{ki} \\
\text{s.t.}\ & \sum_{i \in T} x_{ki} = a_k && \forall k \in S \qquad \text{(oferta)} \\
& \sum_{k \in S} x_{ki} = b_i && \forall i \in T \qquad \text{(demanda)} \\
& x_{ki} \ge 0 && \forall k \in S,\ i \in T
\end{aligned}
$$

El modelo tiene $|S| \cdot |T|$ variables y $|S| + |T|$ ecuaciones. Por su estructura especial (la matriz de
restricciones es totalmente unimodular), el LP tiene soluciones óptimas enteras siempre que todos los $a_k$ y $b_i$
sean enteros.

## La condición de balance

Sumar todas las ecuaciones de oferta y todas las de demanda cuenta dos veces las mismas variables, así que el modelo
solo es factible si

$$
\sum_{k \in S} a_k = \sum_{i \in T} b_i .
$$

Si la oferta supera la demanda, se escriben las restricciones de oferta como $\le$, o se añade un demandante
artificial cuya demanda es la diferencia y cuyos arcos cuestan 0. Con exceso de demanda, se añade del mismo modo un
proveedor artificial. El **problema de asignación** es el caso especial $a_k = b_i = 1$ con variables binarias.

## Heurísticas de construcción

Ambas heurísticas repiten el mismo **paso de construcción**: elegir una celda abierta $(k, i)$, hacer
$x_{ki} := \min\{a_k, b_i\}$ con las cantidades *restantes*, restarla de ambas y bloquear toda fila o columna cuya
cantidad restante llegue a 0. Cada paso bloquea al menos una fila o columna, así que a lo sumo $|S| + |T| - 1$ celdas
quedan positivas; menos si una fila y una columna se bloquean juntas antes del último paso.

**Método de costos crecientes.** Elegir siempre la celda abierta más barata (empates: menor proveedor, luego menor
demandante). Es simple y miope: las celdas baratas al principio pueden forzar celdas caras al final.

**Método de aproximación de Vogel.** Para cada fila y columna abierta calcular el **arrepentimiento**, la diferencia
entre el segundo menor y el menor costo abierto. Elegir la fila o columna con el mayor arrepentimiento y llenar su celda
abierta más barata; recalcular todos los arrepentimientos tras cada paso. Un arrepentimiento grande significa que perder
la celda más barata saldría caro, así que esas filas y columnas se atienden primero. Si en una fila o columna queda una
sola celda abierta, el arrepentimiento no está definido y la asignación restante es forzada.

## Cotas superiores y mejora

Cada heurística devuelve un plan factible, así que su costo es una **cota superior** del costo óptimo. Ninguna
heurística garantiza superar a la otra, aunque Vogel suele ser mejor. Para demostrar la optimalidad, o para mejorar un
plan, se usan métodos de mejora basados en ciclos (stepping-stone, MODI) o simplemente se resuelve el LP con un solver.
