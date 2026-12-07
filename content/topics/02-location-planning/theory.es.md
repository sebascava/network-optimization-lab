## El problema de localización

Las decisiones de localización son estratégicas: una tienda, un depósito o una estación de emergencia se usan
durante años. Un modelo de localización necesita una declaración clara de sus **supuestos**: sitios candidatos
discretos o un plano continuo, una o varias instalaciones, con o sin capacidades, qué objetivo. No hay un único
supuesto correcto, pero debe escribirse, porque decide el modelo.

Objetivos típicos:

- **p-mediana**: elegir $p$ sitios minimizando la suma de distancias ponderadas por la demanda;
- **p-centro**: elegir $p$ sitios minimizando la mayor distancia de cualquier cliente;
- **cubrimiento de conjuntos**: minimizar el número de sitios de modo que cada cliente esté dentro de un umbral;
- **localización con costos fijos**: minimizar los costos fijos de apertura más los costos de transporte.

## Una instalación en el plano

Clientes $i \in I$ en $(x_i, y_i)$ con demanda $d_i$; la instalación puede ubicarse en cualquier punto $(x, y)$:

$$
\min_{x,\, y \in \mathbb{R}} \ \sum_{i \in I} d_i \sqrt{(x_i - x)^2 + (y_i - y)^2}
$$

La demanda **multiplica** la distancia, porque cada unidad de demanda la recorre; los clientes grandes atraen la
instalación. El modelo es no lineal y se resuelve numéricamente, por ejemplo con heurísticas iterativas que mueven
el punto repetidamente hacia un promedio ponderado de las ubicaciones de los clientes.

Sus debilidades son típicas de los modelos simples: el punto óptimo puede ser inutilizable (un río, una
autopista), las distancias por carretera difieren de las líneas rectas, y se ignoran costos, capacidades y el
comportamiento de los clientes.

## Localización con costos fijos

Sitios candidatos $j \in J$ con costo fijo $f_j$; atender al cliente $i$ desde $j$ cuesta $c_{ij}$.

$$
\begin{aligned}
\min\ & \sum_{j \in J} f_j\, y_j + \sum_{i \in I} \sum_{j \in J} c_{ij}\, x_{ij} \\
\text{s.t.}\ & \sum_{j \in J} x_{ij} = 1 && \forall i \in I \qquad \text{(asignación)} \\
& x_{ij} \le y_j && \forall i \in I,\ j \in J \qquad \text{(enlace)} \\
& \sum_{j \in J} y_j \le p && \text{(límite opcional)} \\
& x_{ij}, y_j \in \{0,1\}
\end{aligned}
$$

Sin las restricciones de asignación, la minimización pone todas las variables en cero. Sin enlace, los clientes
podrían asignarse a sitios cerrados y nunca se pagaría un costo fijo.

## El problema de cubrimiento de conjuntos

Un cliente $i$ está **cubierto** por la ubicación $j$ si la distancia $d_{ij}$ es a lo sumo el umbral $S_i$ (por
ejemplo un tiempo legal de respuesta). Esto da el parámetro 0-1 $a_{ij}$ y el modelo

$$
\min \sum_{j \in J} x_j \quad \text{s.t.} \quad \sum_{j \in J} a_{ij}\, x_j \ge 1 \ \ \forall i \in I, \qquad x_j \in \{0,1\}.
$$

Las filas dan las restricciones: $U_i = \{ j : a_{ij} = 1 \}$ lista las ubicaciones que pueden cubrir a $i$. Las
columnas dan las decisiones: $L_j = \{ i : a_{ij} = 1 \}$ lista los clientes que cubre $j$. Cada ubicación cuesta
una unidad. Un umbral menor da menos unos y normalmente requiere más instalaciones.

## Reducción de la matriz

El SCP es NP-difícil, así que primero se reduce su tamaño. Repetir mientras algo cambie:

1. **Fila infactible**: $U_s = \emptyset$ significa que ninguna ubicación puede cubrir a $s$.
2. **Ubicación esencial**: $U_s = \{t\}$ obliga a $x_t = 1$; eliminar la columna $t$ y todas las filas que cubre.
3. **Filas dominantes**: si $U_s \subseteq U_t$, eliminar la fila $t$; cualquier cubrimiento de $s$ también cubre $t$.
4. **Columnas dominadas**: si $L_t \subseteq L_s$, eliminar la columna $t$ y hacer $x_t = 0$; $s$ hace todo lo que hace $t$ al mismo costo.

Las filas se reducen antes que las columnas, y la prueba de columnas se aplica a la matriz ya reducida. Eliminar
una fila no fija ninguna variable. Eliminar una columna dominada puede quitar algunas soluciones óptimas, pero
nunca todas, así que el número óptimo de instalaciones se conserva. Lo que queda tras la reducción se resuelve por
inspección o por ramificación y acotamiento.
