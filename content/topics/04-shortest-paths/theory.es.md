## El problema del camino más corto

Los sistemas de navegación, los planificadores de transporte público y las herramientas de ruteo
de vehículos dependen de un mismo bloque básico: la ruta más barata entre ubicaciones en una red
ponderada $N = (V, E, D)$. El peso $d_{ij}$ de una arista puede ser una distancia, un tiempo de
viaje o un costo.

Un camino $W = (v_1, \dots, v_p)$ tiene el peso

$$
L(W) = \sum_{i=1}^{p-1} d_{v_i v_{i+1}} .
$$

Normalmente se distinguen tres preguntas:

1. el camino más corto de $s$ a **un** destino $z$ (navegación),
2. de $s$ a **todos** los vértices (por ejemplo, un depósito que atiende a todos los clientes),
3. entre **todos los pares** de vértices (necesario antes de planificar recorridos, donde se usa cada distancia entre pares).

Cada pregunta contiene a la anterior, así que un algoritmo para la pregunta 2 también responde la pregunta 1.

Enumerar todos los caminos no es viable: su número crece de forma explosiva con el tamaño de la red.
Tampoco basta con tomar la primera arista más barata: la arista más barata que sale de $s$ muchas
veces no está en el camino más corto. Hace falta un método sistemático.

## Por qué los ciclos negativos rompen el problema

Si un ciclo tiene peso total negativo, cada vuelta adicional al ciclo reduce el peso de la ruta, así
que no existe ningún peso mínimo. Por eso un camino más corto solo existe en redes **sin ciclos
negativos**.

No hay que confundir dos condiciones:

- *no hay ciclos negativos*: necesaria para que el problema tenga sentido;
- *todos los pesos no negativos*, $d_{ij} \ge 0$: condición adicional que necesita el algoritmo de Dijkstra.

Los pesos negativos en sí no son un problema para la definición, pero rompen el argumento de Dijkstra
(ver más abajo).

## El algoritmo de Dijkstra

El algoritmo de Dijkstra responde la pregunta 2 (y la pregunta 1 si se detiene antes). Mantiene para cada vértice

- una **etiqueta de distancia** $d(i)$: la longitud del mejor camino de $s$ a $i$ encontrado hasta ahora,
- un **predecesor** $p(i)$: el vértice anterior a $i$ en ese camino,

y dos conjuntos: $R$, los vértices con etiqueta **provisional**, y $S$, los vértices con etiqueta **definitiva**.

**Inicialización.** $d(s) := 0$, $d(i) := \infty$ para $i \ne s$, $p(s) := 0$, $R := \{s\}$, $S := \emptyset$.

**Iteración.**

1. Elegir $i \in \arg\min\{\, d(k) : k \in R \,\}$.
2. Pasar $i$ de $R$ a $S$: su etiqueta ya es definitiva.
3. Para cada sucesor $k \notin S$ de $i$: si $d(i) + d_{ik} < d(k)$, hacer
   $d(k) := d(i) + d_{ik}$, $p(k) := i$ y añadir $k$ a $R$.

**Parar** cuando $R = \emptyset$ (se conocen todas las distancias) o, para un único destino, en cuanto
$z \in S$. El camino se lee hacia atrás: $z, p(z), p(p(z)), \dots, s$.

El algoritmo es de **etiquetado definitivo** (*label-setting*): en cada iteración exactamente una
etiqueta se vuelve definitiva. Una imagen útil es caminar en la niebla: siempre se avanza al cruce
conocido más cercano.

En una respuesta escrita se debe ver la actualización: etiquetas junto a los vértices de un dibujo o
una tabla con una fila por iteración (vértice elegido, $d$, $p$, $R$, $S$).

## Por qué se puede fijar la menor etiqueta

Supongamos que $i$ tiene la menor etiqueta de $R$. Cualquier otra ruta de $s$ a $i$ empieza dentro de
$S$ y debe salir de $S$ por algún vértice $k \in R$. Su longitud es al menos $d(k) \ge d(i)$, y el resto
de la ruta de $k$ a $i$ no puede acortarla porque todos los pesos son no negativos. Por eso ninguna
ruta encontrada después puede mejorar $d(i)$, y fijar $i$ es seguro.

Justo aquí es donde los pesos negativos rompen el método: una arista negativa después de $k$ podría
hacer que la ruta por $k$ sí fuera más corta.

Una etiqueta asignada a un vértice es solo una **cota superior** hasta que el vértice se fija.
Declararla definitiva demasiado pronto es el error más frecuente.

## Dijkstra bidireccional

Para un único destino $z$ se puede buscar desde ambos extremos: una búsqueda hacia adelante desde $s$
con etiquetas $d$, predecesores $p$ y conjuntos $S_F$, $R_F$, y una búsqueda hacia atrás desde $z$ con
etiquetas $d'$ (distancia hasta $z$), sucesores $s(\cdot)$ y conjuntos $S_B$, $R_B$. En una red dirigida
la búsqueda hacia atrás recorre los arcos en sentido contrario. Las dos búsquedas se alternan, un paso cada una.

**Parar** cuando el vértice recién fijado ya es definitivo en la otra búsqueda. La longitud del camino
más corto es entonces

$$
\min\{\, d(i) + d_{ij} + d'(j) \;:\; i \in S_F,\ j \in S_B \,\}
$$

sobre todos los pares unidos por una arista, o con $i = j$ (entonces $d_{ii} = 0$).

El vértice donde se encuentran las búsquedas **no tiene por qué estar en el camino más corto**; solo
certifica una cota superior $d(m) + d'(m)$. Cualquier ruta más corta debe pasar de un lado al otro por
una arista cuyos extremos ya son definitivos, así que la minimización anterior la encuentra.

Como dos "círculos" de radio pequeño alrededor de $s$ y de $z$ contienen muchos menos vértices que un
círculo grande alrededor de $s$, la búsqueda bidireccional suele etiquetar muchos menos vértices.

## Búsqueda A*

A* cambia solo la regla de elección de Dijkstra: elegir el vértice de $R$ con la menor prioridad

$$
d(i) + h(i),
$$

donde $h(i)$ es una **estimación** de la distancia restante de $i$ a $z$ que nunca la sobreestima (una
cota inferior). En mapas de carreteras, la distancia en línea recta es una estimación de este tipo. Las
etiquetas almacenadas $d$ siguen siendo longitudes reales de caminos; $h$ solo dirige el orden.

Con $h \equiv 0$, A* es Dijkstra. Una buena cota inferior permite a A* omitir vértices que quedan
"detrás" de $s$, sin dejar de ser exacto. Si $h$ sobreestima en algún vértice, A* puede fijar $z$ por una
ruta peor y devolver un camino subóptimo.

## Aceleraciones en la práctica

Las redes de carreteras reales tienen millones de vértices. Además de la búsqueda bidireccional y de A*,
los planificadores de rutas prácticos usan:

- **jerarquías de la red**: los viajes largos usan solo vías principales;
- **atajos precalculados** (por ejemplo, *contraction hierarchies*), que reducen una consulta a unos
  pocos cientos de vértices etiquetados;
- **pesos dependientes del tiempo** y redes expandidas en el tiempo cuando los tiempos de viaje dependen
  de la hora del día.

Todos mantienen la idea básica del etiquetado definitivo con pesos no negativos.
