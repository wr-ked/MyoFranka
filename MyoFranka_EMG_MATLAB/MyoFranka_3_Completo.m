function MyoFranka_3_Completo()
% MYOFRANKA - PASO 3: NORAXON MR3 -> MATLAB -> ROS 2 (IDA / VUELTA)
%
% REQUIERE en esta carpeta:
%   MyoFranka_1_Estados.m
%   calibracion_MyoFranka.mat
%
% MISMA LOGICA DEL PROGRAMA 2 DE BOTONES:
%   BICEPS (estado 1, 0.30 s) -> SELECCIONAR_IDA
%   TRICEPS (estado 2, 0.30 s) -> SELECCIONAR_VUELTA
%   AMBOS (estado 3, 0.40 s) -> INICIAR_CICLO
%   REPOSO (estado 0, 0.35 s) -> permite nuevo gesto
%
% Publica /emg/state continuamente (maximo nominal 50 Hz) y
% /myofranka/orden una vez por cada gesto confirmado.
% No envia directamente articulaciones ni comandos al robot.
% Usar solo con la simulacion mientras se valida el receptor.

%% A. ROS 2: MISMOS TOPICS Y DOMINIO QUE EL PROGRAMA 2 SIM
ROS_DOMAIN_ID = 10;
setenv('ROS_DOMAIN_ID',num2str(ROS_DOMAIN_ID));

estadoTopic = '/emg/state';
ordenTopic = '/myofranka/orden';

nodo = ros2node('/myofranka_emg_matlab',ROS_DOMAIN_ID);
pEstado = ros2publisher(nodo,estadoTopic,'std_msgs/Int32');
pOrden = ros2publisher(nodo,ordenTopic,'std_msgs/String');

mEstado = ros2message(pEstado);
mOrden = ros2message(pOrden);

% Estado invalido antes de recibir muestras EMG validas.
mEstado.data = int32(-1);
send(pEstado,mEstado);

% Avisar fallo al finalizar, si ROS 2 continua disponible.
limpieza = onCleanup(@enviarEstadoInvalido); %#ok<NASGU>
ultimaPublicacion = -inf;
reloj = tic;

fprintf('\nMYOFRANKA COMPLETO: MR3 -> MATLAB -> ROS 2\n');
fprintf('ROS_DOMAIN_ID=%d\n',ROS_DOMAIN_ID);
fprintf('Estado: %s | Orden: %s\n',estadoTopic,ordenTopic);
fprintf('La lectura MR3 y los umbrales personalizados estan en MyoFranka_1_Estados.m\n');
fprintf('IMPORTANTE: usar solo conectado a la simulacion FR3 mientras se valida.\n');

%% B. COMENZAR ADQUISICION Y CLASIFICACION
try
    MyoFranka_1_Estados(@publicar);
catch ME
    fprintf(2,'MYOFRANKA FINALIZADO CON ERROR: %s\n',ME.message);
    enviarEstadoInvalido();
    rethrow(ME);
end

%% C. ENVIAR ESTADO Y EVENTOS ROS 2
    function publicar(estado,modo,orden,envB,envT,t) %#ok<INUSD>
        % Cada evento confirmado se envia UNA SOLA VEZ.
        if ~isempty(orden)
            mOrden.data = orden;
            send(pOrden,mOrden);
            fprintf('ROS 2 -> %s: %s\n',ordenTopic,orden);
        end

        % El estado EMG se envia de forma periodica.
        % HTTP puede limitar la frecuencia alcanzada.
        instante = toc(reloj);
        if instante-ultimaPublicacion >= 0.020 || estado == -1
            mEstado.data = int32(estado);
            send(pEstado,mEstado);
            ultimaPublicacion = instante;
        end
    end

%% D. AVISO DE FINALIZACION O FALLO
    function enviarEstadoInvalido()
        try
            mEstado.data = int32(-1);
            send(pEstado,mEstado);
        catch
            % No ocultar otros errores si ROS 2 deja de estar disponible.
        end
    end
end
