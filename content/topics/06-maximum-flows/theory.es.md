## El problema de flujo máximo

¿Cuántos trenes por día pueden circular de una ciudad a otra, cuánta agua puede entregar un sistema de tuberías,
cuántas personas por minuto pueden salir de un área? Todos son problemas de **flujo máximo**: una red dirigida
$G = (V, E)$ con una fuente $q$ y un sumidero $s$, y en cada arco $[i, j]$ una cota inferior $l_{ij}$ y una cota
superior (capacidad) $u_{ij}$. Las cotas inferiores modelan niveles mínimos de servicio o contratos; a menudo son 0.

La decisión es el flujo $x_{ij}$ en cada arco. Añadir un **arco de retorno** artificial $[s, q]$ con cotas
$(0, \infty)$ cierra el flujo en una circulación:

$$
\begin{aligned}
\max\ & x_{sq} \\
\text{s.t.}\ & \sum_{k \in P(i)} x_{ki} - \sum_{j \in \mathrm{Su}(i)} x_{ij} = 0 && \forall i \in V \\
& l_{ij} \le x_{ij} \le u_{ij} && \forall [i, j] \in E
\end{aligned}
$$

Sin el arco de retorno, la conservación valdría solo en los vértices intermedios y el valor del flujo tendría que
escribirse como la salida de $q$.

## Semicaminos y aumento

Supongamos que se tiene un flujo factible. Un **semicamino** de $q$ a $s$ puede usar arcos en su sentido (**hacia
adelante**) o en contra (**hacia atrás**):

- un arco hacia adelante $[i, j]$ puede llevar $u_{ij} - x_{ij}$ unidades más;
- un arco hacia atrás $[j, i]$ puede llevar $x_{ji} - l_{ji}$ unidades menos.

El aumento $\varepsilon$ es la menor de esas cantidades a lo largo del semicamino. Sumar $\varepsilon$ en los arcos
hacia adelante y restarlo en los arcos hacia atrás mantiene la conservación y las cotas, y eleva el valor del flujo en
$\varepsilon$. Un paso hacia atrás redirige flujo que una elección anterior envió en una dirección desfavorable.

**Criterio de optimalidad.** Un flujo es máximo exactamente cuando no existe un semicamino de aumento de $q$ a $s$.

## El algoritmo de etiquetado de Ford y Fulkerson

Las etiquetas registran cómo se puede alcanzar un vértice y cuánto podría crecer el flujo en el camino:

1. Etiquetar $q$ con $(s^+, \infty)$.
2. Revisar un vértice etiquetado $i$. Para un arco hacia adelante $[i, j]$ con $x_{ij} < u_{ij}$, etiquetar $j$ con
   $(i^+, \min\{\varepsilon_i, u_{ij} - x_{ij}\})$. Para un arco hacia atrás $[j, i]$ con $x_{ji} > l_{ji}$, etiquetar $j$
   con $(i^-, \min\{\varepsilon_i, x_{ji} - l_{ji}\})$.
3. Si $s$ está etiquetado, seguir las etiquetas hasta $q$, aumentar en $\varepsilon_s$, borrar todas las etiquetas y reiniciar.
4. Si no queda ningún vértice etiquetado por revisar, parar: el flujo es máximo.

El orden de revisión no cambia el valor máximo, pero sí qué semicaminos se encuentran; en un ejercicio hay que fijar el
orden para obtener una respuesta única.

## Cortes y dualidad

Un **corte** divide los vértices en $S$ con $q \in S$ y $\bar S$ con $s \in \bar S$. Su capacidad es

$$
c(S, \bar S) = \sum_{i \in S,\ j \in \bar S} u_{ij} \; - \sum_{i \in \bar S,\ j \in S} l_{ij} .
$$

Cada unidad de flujo debe cruzar de $S$ a $\bar S$, y el flujo que debe regresar (cotas inferiores de los arcos hacia
atrás) no cuenta, así que **todo valor de flujo es a lo sumo toda capacidad de corte** (dualidad débil). El **teorema de
flujo máximo y corte mínimo** afirma que el flujo máximo es igual a la capacidad del corte mínimo (dualidad fuerte).

Cuando el algoritmo de etiquetado se detiene, los vértices etiquetados forman un corte mínimo: todos los arcos que salen
de $S$ están llenos y todos los que entran en $S$ están en su cota inferior. El corte mínimo muestra el cuello de botella
de la red, que es donde una inversión en capacidad daría frutos.
