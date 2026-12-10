function MyoFranka_2_Prueba_ROS_SIM()
% MYOFRANKA - PROGRAMA 2 DE PRUEBA PARA FR3 SIMULADO.
% IMPORTANTE: utilizar SOLO con la simulacion y la puerta EMG de ROS 2.
% No se necesitan electrodos ni datos de Noraxon.
% Cada boton fija un estado; REPOSO permite confirmar un gesto nuevo.
% Se publican /emg/state continuamente y /myofranka/orden al confirmar
% la seleccion de direccion o la cocontraccion. La puerta se arma aparte.

%% A. CONFIGURACION DE ROS 2
% La puerta y la simulacion ROS 2 utilizan el dominio 10.
% Configurarlo ANTES de crear el nodo, igual que en Ubuntu.
ROS_DOMAIN_ID = 10;
setenv('ROS_DOMAIN_ID',num2str(ROS_DOMAIN_ID));
fprintf('MYOFRANKA: ROS_DOMAIN_ID = %d\n',ROS_DOMAIN_ID);

% Topics que consume la puerta de ciclo:
% /emg/state        std_msgs/Int32
% /myofranka/orden  String: SELECCIONAR_IDA/VUELTA, INICIAR_CICLO
estadoTopic = '/emg/state';
raiz = '/myofranka';

nodo = ros2node('/myofranka_sim_matlab',ROS_DOMAIN_ID);
pEstado = ros2publisher(nodo,estadoTopic,'std_msgs/Int32');
pOrden = ros2publisher(nodo,[raiz '/orden'],'std_msgs/String');

mEstado = ros2message(pEstado);
mOrden = ros2message(pOrden);

%% B. VENTANA PARA ELEGIR EL ESTADO EMG MANUALMENTE
fig = figure('Name','MYOFRANKA - SIMULACION FR3 (DOMINIO 10)', ...
    'NumberTitle','off','MenuBar','none','ToolBar','none', ...
    'Position',[200 200 550 340]);
setappdata(fig,'estadoManual',int32(0));
setappdata(fig,'reiniciar',false);

etiqueta = uicontrol(fig,'Style','text', ...
    'String','EMG: REPOSO', ...
    'Position',[40 275 470 38],'FontSize',13);

uicontrol(fig,'Style','pushbutton','String','REPOSO (0)', ...
    'Position',[35 210 225 55],'FontSize',12, ...
    'Callback',@(~,~) setappdata(fig,'estadoManual',int32(0)));
uicontrol(fig,'Style','pushbutton','String','BICEPS (1)', ...
    'Position',[285 210 225 55],'FontSize',12, ...
    'Callback',@(~,~) setappdata(fig,'estadoManual',int32(1)));
uicontrol(fig,'Style','pushbutton','String','TRICEPS (2)', ...
    'Position',[35 140 225 55],'FontSize',12, ...
    'Callback',@(~,~) setappdata(fig,'estadoManual',int32(2)));
uicontrol(fig,'Style','pushbutton','String','AMBOS (3) - INICIAR CICLO', ...
    'Position',[285 140 225 55],'FontSize',10, ...
    'Callback',@(~,~) setappdata(fig,'estadoManual',int32(3)));
uicontrol(fig,'Style','pushbutton','String','FALLO EMG (-1)', ...
    'Position',[35 70 225 55],'FontSize',12, ...
    'Callback',@(~,~) setappdata(fig,'estadoManual',int32(-1)));
uicontrol(fig,'Style','pushbutton','String','REINICIAR PRUEBA', ...
    'Position',[285 70 225 55],'FontSize',12, ...
    'Callback',@(~,~) setappdata(fig,'reiniciar',true));

%% C. MAQUINA DE ESTADOS Y ENVIO PERIODICO
estadoAnterior = int32(-2);
desdeEstado = 0;
listo = false;           % Debe permanecer en reposo antes de cada gesto.
fallo = false;           % Un -1 bloquea el ensayo hasta reiniciar.
reloj = tic;
ultimoEnvio = -inf;
modo = 'SIN SELECCION';

fprintf('\nSIMULACION ROS 2. Topics en %s\n',raiz);
fprintf('La puerta debe armarse aparte con /myofranka/armar mientras EMG=0.\n');
fprintf('Pulsa REPOSO y mantenlo 350 ms antes de cada gesto.\n');
fprintf('BICEPS selecciona IDA; TRICEPS selecciona VUELTA.\n');
fprintf('Despues de volver a reposo, manten AMBOS 400 ms para ejecutar el modo.\n');
fprintf('Cierra la ventana para terminar.\n');

while isgraphics(fig)
    t = toc(reloj);
    estado = getappdata(fig,'estadoManual');

    % Se puede resetear manualmente la PRUEBA tras fallo, nunca un robot real.
    if getappdata(fig,'reiniciar')
        setappdata(fig,'reiniciar',false);
        setappdata(fig,'estadoManual',int32(0));
        estado = int32(0);
        estadoAnterior = int32(-2);
        desdeEstado = t;
        listo = false;
        fallo = false;
        fprintf('PRUEBA REINICIADA.\n');
    end

    if estado ~= estadoAnterior
        estadoAnterior = estado;
        desdeEstado = t;
        fprintf('[%.2f s] EMG=%d\n',t,estado);
    end

    orden = '';
    if estado == -1
        if ~fallo
            fprintf(2,'FALLO SIMULADO. CONTROL BLOQUEADO.\n');
            fallo = true;
            listo = false;
        end
    elseif ~fallo
        if estado == 0 && t-desdeEstado >= 0.35
            listo = true;
        elseif listo && estado == 3 && t-desdeEstado >= 0.40
            orden = 'INICIAR_CICLO';
            listo = false;
        elseif listo && estado == 1 && t-desdeEstado >= 0.30
            orden = 'SELECCIONAR_IDA';
            modo = 'IDA';
            listo = false;
        elseif listo && estado == 2 && t-desdeEstado >= 0.30
            orden = 'SELECCIONAR_VUELTA';
            modo = 'VUELTA';
            listo = false;
        end
    end

    % Cada gesto confirmado genera UN SOLO evento ROS 2.
    if ~isempty(orden)
        mOrden.data = orden;
        send(pOrden,mOrden);
        fprintf('>>> ORDEN: %s\n',orden);
    end

    % La telemetria se publica con objetivo 50 Hz (20 ms).
    if t-ultimoEnvio >= 0.020
        mEstado.data = int32(estado);
        send(pEstado,mEstado);
        ultimoEnvio = t;
    end

    if isgraphics(etiqueta)
        if fallo
            texto = sprintf('CONTROL BLOQUEADO | EMG: %d',estado);
        else
            texto = sprintf('MODO: %s | EMG: %d',modo,estado);
        end
        set(etiqueta,'String',texto);
    end
    drawnow limitrate;
    pause(0.005);
end

% Al finalizar la interfaz, se intenta publicar un estado invalido.
try
    mEstado.data = int32(-1);
    send(pEstado,mEstado);
catch
end
fprintf('Simulacion de botones ROS 2 terminada.\n');
end
