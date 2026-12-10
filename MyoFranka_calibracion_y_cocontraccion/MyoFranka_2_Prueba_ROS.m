function MyoFranka_2_Prueba_ROS()
% MYOFRANKA - PASO 2: PROBAR TOPICS ROS 2 SIN ELECTRODOS.
%
% Aparece una ventana con botones. Cada boton simula un estado EMG.
% Se publica el estado a 50 Hz, sin depender de input() ni de Noraxon.
% Usamos topics de PRUEBA para no accionar el robot por accidente.
%
% BICEPS selecciona IDA; TRICEPS selecciona VUELTA; AMBOS ejecuta el modo.
% La pulsacion queda activa hasta pulsar REPOSO.
% El ciclo se solicita una sola vez; para repetir hay que volver a REPOSO.

%% A. CONFIGURACION DE ROS 2
% En un PC con MATLAB ROS Toolbox, ROS_DOMAIN_ID debe coincidir con ROS 2.
% Modificarlo ANTES de crear el nodo si vuestro laboratorio usa otro ID.
% setenv('ROS_DOMAIN_ID','0');

% Cambiar a false SOLAMENTE cuando ya se haya validado todo y no haya
% ningun controlador fisico conectado sin supervisar.
soloPruebas = true;
if soloPruebas
    estadoTopic = '/emg/state_test';
    raiz = '/myofranka_test';
else
    estadoTopic = '/emg/state';
    raiz = '/myofranka';
end

nodo = ros2node('/myofranka_prueba_matlab');
pEstado = ros2publisher(nodo,estadoTopic,'std_msgs/Int32');
pModo = ros2publisher(nodo,[raiz '/modo'],'std_msgs/Int32');
pOrden = ros2publisher(nodo,[raiz '/orden'],'std_msgs/String');

mEstado = ros2message(pEstado);
mModo = ros2message(pModo);
mOrden = ros2message(pOrden);

%% B. VENTANA PARA ELEGIR EL ESTADO EMG MANUALMENTE
fig = figure('Name','MYOFRANKA - PRUEBA MANUAL ROS 2', ...
    'NumberTitle','off','MenuBar','none','ToolBar','none', ...
    'Position',[200 200 550 340]);
setappdata(fig,'estadoManual',int32(0));
setappdata(fig,'reiniciar',false);

etiqueta = uicontrol(fig,'Style','text', ...
    'String','PRUEBA EMG: REPOSO',  ...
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
modo = int32(0);          % 0=sin seleccionar; 1=ida; 2=vuelta.
estadoAnterior = int32(-2);
desdeEstado = 0;
listo = false;           % Debe permanecer en reposo antes de cada gesto.
fallo = false;           % Un -1 bloquea el ensayo hasta reiniciar.
reloj = tic;
ultimoEnvio = -inf;

fprintf('\nPRUEBA ROS 2. Topics en %s\n',raiz);
fprintf('Pulsa REPOSO y mantenlo 350 ms antes de cada orden.\n');
fprintf('BICEPS selecciona IDA; TRICEPS selecciona VUELTA.\n');
fprintf('Despues de volver a reposo, manten AMBOS 400 ms para ejecutar.\n');
fprintf('Cierra la ventana para terminar.\n');

while isgraphics(fig)
    t = toc(reloj);
    estado = getappdata(fig,'estadoManual');

    % Se puede resetear manualmente la PRUEBA tras fallo, nunca un robot real.
    if getappdata(fig,'reiniciar')
        setappdata(fig,'reiniciar',false);
        setappdata(fig,'estadoManual',int32(0));
        modo = int32(0);
        estado = int32(0);
        estadoAnterior = int32(-2);
        desdeEstado = t;
        listo = false;
        fallo = false;
        fprintf('PRUEBA REINICIADA (sin actuadores).\n');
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
            modo = int32(1);
            listo = false;
        elseif listo && estado == 2 && t-desdeEstado >= 0.30
            orden = 'SELECCIONAR_VUELTA';
            modo = int32(2);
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
        mModo.data = int32(modo);
        send(pEstado,mEstado);
        send(pModo,mModo);
        ultimoEnvio = t;
    end

    if isgraphics(etiqueta)
        textoModo='PRUEBA';
        if fallo
            textoModo = [textoModo ' (BLOQUEADO)'];
        end
        set(etiqueta,'String',sprintf('MODO: %s | EMG: %d',textoModo,estado));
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
fprintf('Prueba ROS 2 terminada.\n');
end
