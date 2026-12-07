## Ruteo por arcos versus ruteo por nodos

Los problemas de ruteo de vehículos se dividen en dos familias. En el **ruteo por nodos** los clientes están en los
vértices (entrega de paquetes, problema del viajante). En el **ruteo por arcos** el servicio ocurre a lo largo de las
aristas: barrido de calles, limpieza de nieve, recolección de residuos, lectura de medidores, señalización vial. Las
preguntas básicas del ruteo por arcos son: ¿se puede recorrer cada calle exactamente una vez en un recorrido cerrado?, y si
no, ¿qué calles deben recorrerse dos veces para que el recorrido sea lo más corto posible?

## Grafos eulerianos

Un recorrido cerrado que usa cada arista exactamente una vez es un **circuito euleriano**; un grafo que tiene uno es un
**grafo euleriano**.

**Teorema.** Un grafo conexo tiene un circuito euleriano si y solo si todos sus vértices tienen grado par.

La razón: cada visita a un vértice usa una arista para llegar y otra para salir, así que las aristas de cada vértice van en
pares. Recíprocamente, en un grafo conexo con grados pares un recorrido solo puede bloquearse en su inicio, y las aristas
restantes vuelven a tener grados pares, así que se pueden encontrar y unir subcircuitos. Un grafo conexo con exactamente dos
vértices impares tiene un **camino euleriano** que empieza en un vértice impar y termina en el otro.

Los circuitos eulerianos no son únicos, pero todos usan cada arista una vez, así que todos tienen el mismo costo
$\sum_{(i,j) \in E} c_{ij}$.

## Construir un circuito euleriano

1. $Z := (s)$.
2. Sea $v$ el vértice de menor índice en $Z$ que aún tiene una arista no visitada.
3. Desde $v$, caminar por aristas no visitadas, siempre hacia el extremo de menor índice, hasta que el vértice actual no
   tenga aristas no visitadas; esto ocurre en $v$. El recorrido es un subcircuito $K$.
4. Reemplazar la primera aparición de $v$ en $Z$ por $K$. Repetir mientras queden aristas no visitadas.

Las reglas de índices solo sirven para que el resultado sea único en los ejercicios; cualquier elección produce un circuito válido.

## El problema del cartero chino

Si algunos vértices tienen grado impar, algunas aristas deben recorrerse más de una vez. El **problema del cartero chino**
busca el recorrido cerrado más corto que recorre cada arista al menos una vez:

1. $V_u$ := los vértices de grado impar (su número es par por el lema del apretón de manos).
2. Calcular las distancias de caminos más cortos $d_{ij}$ entre todos los pares de $V_u$.
3. Encontrar un **emparejamiento perfecto de costo mínimo** $M$: dividir $V_u$ en pares con distancia total mínima.
4. Para cada par de $M$, añadir por segunda vez las aristas de su camino más corto; ahora todos los grados son pares.
5. Construir un circuito euleriano en este grafo ampliado y leer las aristas repetidas como recorridas dos veces.

La longitud del recorrido es

$$
\sum_{(i,j) \in E} c_{ij} + \sum_{(i,j) \in M} d_{ij} .
$$

## Emparejamiento y complejidad

Para $2k$ vértices impares hay $(2k - 1)(2k - 3) \cdots 3 \cdot 1$ emparejamientos perfectos: 3 para cuatro vértices, 15 para
seis, 945 para diez y más de 650 millones para veinte. La enumeración sirve para casos pequeños; si no, el emparejamiento se
resuelve como un MIP:

$$
\min \sum_{(i,j) \in E_u} d_{ij}\, x_{ij} \quad \text{s.t.} \quad \sum_{(i,j) \in \delta(k)} x_{ij} = 1 \ \ \forall k \in V_u, \qquad x_{ij} \in \{0,1\},
$$

donde $\delta(k)$ contiene los pares con extremo $k$ (también existen algoritmos polinomiales eficientes de emparejamiento).
Tiempos de ejecución como $O(2^n)$ crecen tan rápido que incluso instancias modestas se vuelven intratables; este
comportamiento exponencial es típico de los problemas NP-difíciles.
