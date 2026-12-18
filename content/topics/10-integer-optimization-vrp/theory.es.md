## El problema

El problema de ruteo de vehículos con capacidad (CVRP) tiene un depósito, clientes con demandas $q_i$ y vehículos idénticos de capacidad $Q$. Cada cliente es atendido por exactamente una ruta, cada ruta empieza y termina en el depósito y su carga no puede exceder $Q$. El objetivo es la distancia total mínima. Con un vehículo y capacidad suficiente es el TSP, así que es al menos igual de difícil. Se combinan dos decisiones: qué clientes comparten vehículo (agrupación) y en qué orden los visita cada vehículo (ruteo).

## Modelo y cortes

Con variables de arco $x_{ij}$, un arco entrante y uno saliente por cliente y a lo sumo $K$ arcos que salen del depósito, las variables de carga $u_i$ con $u_j\ge u_i+q_j-Q(1-x_{ij})$ y $q_i\le u_i\le Q$ prohíben subtours sin el depósito e imponen la capacidad. El término de gran $M$ da una relajación débil. Una familia más fuerte son las desigualdades de capacidad redondeadas: al menos $\lceil q(S)/Q\rceil$ arcos deben entrar en todo conjunto de clientes $S$. Son exponencialmente muchas, así que Branch & Cut las añade solo cuando la solución del LP viola alguna.

## Heurísticas de construcción

El algoritmo de ahorros empieza con un viaje de ida y vuelta por cliente y une rutas por ahorro decreciente $s_{ij}=c_{0i}+c_{0j}-c_{ij}$, uniendo solo extremos de rutas distintas cuando la carga se mantiene dentro de $Q$. Es rápido y suele quedar unos pocos puntos porcentuales por encima del óptimo. El algoritmo de barrido ordena los clientes por su ángulo alrededor del depósito, llena los vehículos en ese orden y resuelve un TSP pequeño por grupo; su resultado depende del cliente inicial.

## Mejora entre rutas

La búsqueda local con varias rutas usa reubicación (mover un cliente), intercambio (permutar dos clientes de rutas distintas), 2-opt (invertir un tramo de una ruta) y 2-opt* (intercambiar las colas de dos rutas). Todo movimiento debe mantener factibles las cargas. La reubicación y el intercambio cambian la agrupación; 2-opt solo el orden dentro de una ruta.

## Metaheurísticas

Una metaheurística guía estos movimientos para que la búsqueda escape de óptimos locales; no da cota ni prueba de optimalidad. El recocido simulado acepta un vecino peor con probabilidad $e^{-\Delta/T}$ y reduce la temperatura $T$ con el tiempo. La búsqueda tabú pasa siempre al mejor vecino admisible y prohíbe los movimientos recientes durante varias iteraciones, salvo que una regla de aspiración permita una nueva mejor solución. La búsqueda de vecindad grande destruye parte de la solución y la repara; los algoritmos genéticos codifican una solución como un recorrido gigante y lo dividen en rutas con un procedimiento de partición.
