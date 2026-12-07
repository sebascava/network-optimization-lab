## El enfoque de optimización

Los problemas de planificación en logística y transporte se resuelven en cuatro pasos:

1. **Esbozar el problema**: qué se decide, cuál es la meta, qué condiciones deben cumplirse.
2. **Formular un modelo matemático**, normalmente un programa lineal (LP) o un programa entero mixto (MIP),
   a menudo sobre una red.
3. **Elegir un método de solución**: exacto (óptimo garantizado) o heurístico (bueno pero no garantizado).
4. **Resolver y analizar** la solución; si no es utilizable, volver al paso 1.

En este curso se supone que toda la información se conoce de antemano (modelos estáticos y deterministas).

## Del problema real al modelo

| Problema real | Modelo |
|---|---|
| entidades del problema (productos, ciudades, máquinas) | **conjuntos** |
| datos (beneficios, distancias, capacidades) | **parámetros** |
| decisiones del problema | **variables de decisión** |
| objetivo de planificación | **función objetivo** |
| marco de condiciones | **restricciones** |

Un **parámetro** tiene un valor conocido; una **variable** tiene un valor desconocido pero un **dominio**
conocido. Solo las variables necesitan dominio: binario $\{0,1\}$ para decisiones sí/no, entero $\mathbb{N}$
para conteos, continuo $\mathbb{R}_{\ge 0}$ para cantidades. Una cantidad que relaciona dos entidades lleva dos
índices, por ejemplo $x_{ij}$ para la cantidad enviada de $i$ a $j$.

Describe cada restricción **primero con palabras** y luego tradúcela. Por último, prueba el modelo con un
ejemplo pequeño: escribe cada restricción con números y comprueba que hace lo que dicen las palabras.

## Forma explícita e implícita

La **forma explícita** escribe los números directamente:

$$
\max\ 25 x_1 + 15 x_2 \quad \text{s.t.}\quad 3 x_1 + x_2 \le 21,\ \ x_1 + 2 x_2 \le 12,\ \ x_1, x_2 \in \mathbb{N}.
$$

La **forma implícita** usa conjuntos y parámetros, de modo que el mismo modelo sirve para cualquier dato:

$$
\begin{aligned}
\max\ & \sum_{i \in P} p_i\, x_i \\
\text{s.t.}\ & \sum_{i \in P} t_{ij}\, x_i \le c_j && \forall j \in M \\
& x_i \in \mathbb{N} && \forall i \in P
\end{aligned}
$$

En la forma implícita hay que definir cada conjunto, parámetro y variable, porque los símbolos son lo único que
transmite el significado. Los problemas realistas la necesitan: una restricción "para todo $j \in M$" representa
cientos de restricciones escritas.

## Patrones estándar

| Patrón | Fórmula | Significado |
|---|---|---|
| Capacidad | $\sum_{i} a_{ij} x_i \le c_j \ \forall j$ | el uso de cada recurso dentro de su límite |
| A lo sumo $k$ | $\sum_{j} y_j \le k$ | elegir a lo sumo $k$ opciones |
| Asignación | $\sum_{j} x_{ij} = 1 \ \forall i$ | cada cliente a exactamente un sitio |
| Enlace | $x_{ij} \le y_j \ \forall i, j$ | asignar solo a un sitio abierto |
| Dependencia | $y_B \le y_A$ | B solo si A |
| Exclusión mutua | $y_A + y_B \le 1$ | no ambos |

Un modelo siempre es un compromiso: cuanto más simple, menos realista; cuanto más realista, más difícil de
resolver. Un modelo que ignora la geografía, el comportamiento de los clientes o las capacidades puede dar una
solución óptima en el papel pero inutilizable en la práctica.
