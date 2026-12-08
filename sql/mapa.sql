-- Posición física de cada ubicación (pasillo, profundidad = posición a lo largo del pasillo, altura = nivel).
select numero      ubicacion,
       pasillo,
       profundidad,
       altura
  from ubicaciones_mapa
 where codigo_empresa = :empresa
   and codigo_almacen = :almacen
   and codigo_zona    = :zona
   and nvl(bloqueo, 'N') <> 'S'   -- las ubicaciones bloqueadas no se pintan
