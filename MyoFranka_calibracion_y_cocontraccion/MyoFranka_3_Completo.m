function MyoFranka_3_Completo()
% MYOFRANKA - PASO 3: NORAXON MR3 -> MATLAB -> ROS 2
%
% REQUIERE el archivo MyoFranka_1_Estados.m EN LA MISMA CARPETA.
% Ese archivo CARGA calibracion_MyoFranka.mat (no recalibra),
% recibe HTTP, filtra la EMG y ejecuta la maquina de estados.
% Este archivo SOLO gestiona ROS 2.
%
% ESTADOS MUSCULARES: /emg/state (Int32)
%   0 = reposo; 1 = biceps; 2 = triceps; 3 = ambos; -1 = error
% ORDENES: /myofranka/orden (String):
%   SELECCIONAR_IDA, SELECCIONAR_VUELTA, INICIAR_CICLO
%
% SEGURIDAD: este codigo publica INTENCIONES, no mueve el robot.
% Un nodo ROS 2 independiente debe validar trayectorias, limites, colisiones,
% interrupciones de movimiento, arm/disarm y parada de emergencia.

%% A. ELEGIR ENTRE PRUEBA Y TOPICS REALES
% Se comienza publicando en topics de PRUEBA para no accionar ningun
% controlador que ya este suscrito a /emg/state.
% Ponlo en false SOLO cuando hayas validado el flujo y el robot este seguro.
soloPruebas = true;

% Si tu entorno ROS 2 usa un dominio distinto, ajustalo ANTES del ros2node:
% setenv('ROS_DOMAIN_ID','0');

if soloPruebas
    estadoTopic = '/emg/state_test';
    raiz = '/myofranka_test';
else
    estadoTopic = '/emg/state';
    raiz = '/myofranka';
end

%% B. CREAR PUBLICADORES ROS 2
nodo = ros2node('/myofranka_emg_matlab');
pEstado = ros2publisher(nodo,estadoTopic,'std_msgs/Int32');
pOrden = ros2publisher(nodo,[raiz '/orden'],'std_msgs/String');

mEstado = ros2message(pEstado);
mOrden = ros2message(pOrden);

% Iniciar con estado invalido hasta cargar la calibracion y recibir EMG valida.
mEstado.data = int32(-1);
send(pEstado,mEstado);

% Avisar -1 tambien al cerrar el programa (Ctrl+C o error).
limpieza = onCleanup(@enviarEstadoInvalido); %#ok<NASGU>

ultimaPublicacion = -inf;
reloj = tic;

fprintf('\nMYOFRANKA FINAL: MR3 -> MATLAB -> ROS 2\n');
fprintf('Cargando calibracion_MyoFranka.mat desde la carpeta del PASO 1.\n');
fprintf('Cocontraccion flexible implementada en PASO 1.\n');
fprintf('Topic de estado: %s\n',estadoTopic);
fprintf('Topic de ordenes: %s\n',[raiz '/orden']);
if soloPruebas
    fprintf('MODO PRUEBA: no se usan los topics del robot.\n');
else
    fprintf(2,'ATENCION: TOPICS REALES. NO ARMAR ROBOT SIN VALIDACION.\n');
end

% La funcion del PASO 1 realiza TODA la adquisicion y llama a publicar().
% No genera ninguna orden articular directa.
try
    MyoFranka_1_Estados(@publicar);
catch ME
    % Si hay un error fatal, intentar avisar a ROS 2 antes de finalizar.
    fprintf(2,'MYOFRANKA FINALIZADO CON ERROR: %s\n',ME.message);
    enviarEstadoInvalido();
    rethrow(ME);
end

%% C. FUNCION CALLBACK: SE EJECUTA AL RECIBIR UN LOTE HTTP
    function publicar(estado,~,orden,~,~,~)
        % Generar un evento UNICAMENTE cuando la maquina de estados
        % confirma un gesto. No se repite a 50 Hz.
        if ~isempty(orden)
            mOrden.data = orden;
            send(pOrden,mOrden);
        end

        % Datos de supervision, como maximo a 50 Hz (20 ms).
        % Si HTTP va lento, la frecuencia sera inferior.
        instante = toc(reloj);
        if instante-ultimaPublicacion >= 0.020 || estado == -1
            mEstado.data = int32(estado);
            send(pEstado,mEstado);
            ultimaPublicacion = instante;
        end
    end

%% D. AVISO DE FALLO EN ROS 2
    function enviarEstadoInvalido()
        try
            mEstado.data = int32(-1);
            send(pEstado,mEstado);
        catch
            % Si tambien se ha caido ROS 2, no ocultar el error anterior.
        end
    end
end
