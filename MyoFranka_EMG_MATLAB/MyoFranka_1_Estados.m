function MyoFranka_1_Estados(callback)
% MYOFRANKA - PASO 1: NORAXON MR3 -> MATLAB -> ESTADOS EN PANTALLA
%
% LEE UNA CALIBRACION REAL YA GUARDADA: calibracion_MyoFranka.mat
% NO hace una calibracion nueva ni requiere ROS 2.
%
% USO:
%   MyoFranka_1_Estados
%
% Opcionalmente, el PASO 3 llama a esta funcion pasando una callback:
%   callback(estado, modo, orden, envBiceps, envTriceps, tiempo)
%
% ESTADOS MUSCULARES: -1=fallo; 0=reposo; 1=biceps;
%                      2=triceps; 3=cocontraccion
% SELECCION: 0=sin seleccionar; 1=IDA; 2=VUELTA.
% Biceps durante 0.30 s: SELECCIONAR_IDA.
% Triceps durante 0.30 s: SELECCIONAR_VUELTA.
% Cocontraccion durante 0.40 s: INICIAR_CICLO (no cambia seleccion).
%
% SEGURIDAD: este programa NO mueve el robot. Las peticiones HTTP no
% garantizan por si mismas la novedad ni las marcas de tiempo de las muestras.

if nargin < 1
    callback = [];
end

%% A. CONFIGURACION DE ADQUISICION
ipMR3 = '192.168.1.127';
%ipMR3 = '172.27.202.202';
puerto = 9220;
modoSenal = 'RAW';     % Debe coincidir con la calibracion y con MR3.
Fs = 1500;            % Frecuencia real configurada en MR3, en Hz.
ventanaSeg = 0.10;    % 100 ms: media movil causal para la envolvente.
timeoutHTTP = 0.6;    % Espera maxima por peticion; NO es una pausa fija.
limiteSinDatos = 0.8; % Bloquear si faltan muestras frescas demasiado tiempo.

% AJUSTES DE RECONOCIMIENTO DE GESTOS Y SELECCION IDA/VUELTA
% 0.65 significa que para detectar la cocontraccion basta con alcanzar
% el 65%% del tramo entre reposo y umbral ON INDIVIDUAL, en AMBOS musculos.
% BAJAR a 0.60 la hace mas sensible; SUBIR a 0.75 la hace mas estricta.
factorCo = 0.65;
tiempoIndividual = 0.30; % Confirmacion de biceps o triceps (s).
tiempoCo = 0.40;         % Ambos musculos deben coincidir 400 ms.
tiempoReposo = 0.35;     % Volver a reposo antes del siguiente gesto.

% El archivo de calibracion debe estar EN LA MISMA CARPETA de este .m.
carpeta = fileparts(mfilename('fullpath'));
archivoCal = fullfile(carpeta, 'calibracion_MyoFranka.mat');

%% B. CARGAR Y VALIDAR LA CALIBRACION (SIN REPETIRLA)
if ~isfile(archivoCal)
    error('Falta el archivo de calibracion: %s', archivoCal);
end
s = load(archivoCal, 'calibracion');
if ~isfield(s, 'calibracion')
    error('El archivo .mat no contiene la estructura calibracion.');
end
cal = s.calibracion;
% UMBRALES DE ACTIVACION INDIVIDUAL
cal.umbralF = 55;       % Biceps (antes 47.82)
cal.umbralE = 65;       % Triceps (antes 58.51)
campos = {'modoSenal','Fs','ventanaSeg','indiceFlexor','indiceExtensor', ...
          'offsetF','offsetE','baseF','baseE','umbralF','umbralE', ...
          'umbralF_off','umbralE_off'};
if ~isstruct(cal) || ~all(isfield(cal,campos))
    error('El archivo de calibracion no tiene todos los campos necesarios.');
end
if ~strcmpi(char(cal.modoSenal),modoSenal) || cal.Fs ~= Fs || ...
        abs(cal.ventanaSeg-ventanaSeg) > 1e-8
    error('RAW/ENV, Fs o ventana no coinciden con la calibracion guardada.');
end

indiceBiceps = double(cal.indiceFlexor); % Flexor de la calibracion = BICEPS.
indiceTriceps = double(cal.indiceExtensor); % Extensor = TRICEPS.
if indiceBiceps == indiceTriceps
    error('Los indices de biceps y triceps no pueden ser iguales.');
end
valores = [cal.offsetF cal.offsetE cal.baseF cal.baseE cal.umbralF ...
           cal.umbralE cal.umbralF_off cal.umbralE_off];
if any(~isfinite(valores)) || cal.umbralF_off >= cal.umbralF || ...
        cal.umbralE_off >= cal.umbralE
    error('La calibracion contiene valores invalidos o umbrales mal ordenados.');
end

N = max(1,round(Fs*ventanaSeg));

% UMBRALES ESPECIALES DE COCONTRACCION:
% Para reconocer AMBOS no exigimos dos ON individuales simultaneos.
% Sin embargo, no bajamos del OFF + un margen para evitar ruido de reposo.
umbralCoB = max(cal.umbralF_off + 0.10*(cal.umbralF-cal.umbralF_off), ...
                cal.baseF + factorCo*(cal.umbralF-cal.baseF));
umbralCoT = max(cal.umbralE_off + 0.10*(cal.umbralE-cal.umbralE_off), ...
                cal.baseE + factorCo*(cal.umbralE-cal.baseE));
if umbralCoB >= cal.umbralF || umbralCoT >= cal.umbralE
    error('Los umbrales de cocontraccion no son menores que los individuales.');
end

fprintf('\nCALIBRACION CARGADA: %s\n',archivoCal);
fprintf('BICEPS: index=%g | ON=%.3f OFF=%.3f CO=%.3f\n', ...
    indiceBiceps,cal.umbralF,cal.umbralF_off,umbralCoB);
fprintf('TRICEPS: index=%g | ON=%.3f OFF=%.3f CO=%.3f\n', ...
    indiceTriceps,cal.umbralE,cal.umbralE_off,umbralCoT);
fprintf('CO usa umbrales menores, pero exige %.2f segundos sostenidos.\n',tiempoCo);
fprintf('Comprueba fisicamente que index %g=BICEPS y %g=TRICEPS.\n', ...
    indiceBiceps,indiceTriceps);

%% C. COMPROBAR MR3 Y LA PRESENCIA DE LOS DOS CANALES
url = sprintf('http://%s:%d/samples',ipMR3,puerto);
opts = weboptions('Timeout',timeoutHTTP,'ContentType','json');
fprintf('\nConectando a MR3: %s\n',url);
conectado = false;
relojConexion = tic;
while toc(relojConexion) < 8
    try
        paquete = webread(url,opts);
        [xb,xt] = extraerCanales(paquete,indiceBiceps,indiceTriceps);
        if ~isempty(xb) && ~isempty(xt) && numel(xb)==numel(xt)
            conectado = true;
            break;
        end
    catch ME
        ultimoError = ME.message; %#ok<NASGU>
    end
    pause(0.05); % Solo durante la comprobacion inicial.
end
if ~conectado
    error(['No llegan los dos canales calibrados desde MR3. ' ...
           'Comprueba HTTP Streaming, Measure e indices 0 y 1.']);
end
fprintf('Primer paquete valido: %d muestras por musculo.\n',numel(xb));
fprintf('Comprobacion de reposo al inicio: relaja ambos musculos.\n');

%% D. FILTRO EFICIENTE Y ESTADO INTERNO
bufferB = zeros(N,1); bufferT = zeros(N,1);
sumaB = 0; sumaT = 0; pos = 1; muestrasEnBuffer = 0;
envB = NaN; envT = NaN;
onB = false; onT = false; coON = false;
estado = int32(-1);
modo = int32(0);          % Seleccion: 0=NINGUNA, 1=IDA, 2=VUELTA.
listo = false;           % No aceptar gestos hasta reposo estable.
falloBloqueado = false;  % Si falta EMG, solo se rearma reiniciando.
desdeEstado = NaN;
desdeReposo = NaN;
ultimoPaquete = tic;
relojPantalla = tic;
relojGlobal = tic;
aviso = false;

% Si un lote identico se repite, no sirve de prueba de datos nuevos.
% Este detector conservador ayuda ante respuestas HTTP almacenadas/repetidas.
ultimoB = [];
ultimoT = [];

fprintf('\nLECTURA EMG EN DIRECTO. Pulsa Ctrl+C para terminar.\n');
fprintf('BICEPS selecciona IDA; TRICEPS selecciona VUELTA; AMBOS inicia ciclo.\n');
fprintf('Reposo %.2f s antes de cada gesto; 0.30 s individual, 0.40 s cocontraccion.\n\n',tiempoReposo);

%% E. ADQUISICION CONTINUA
while true
    falloHTTP = false;
    try
        paquete = webread(url,opts);
        [xb,xt] = extraerCanales(paquete,indiceBiceps,indiceTriceps);
    catch ME
        falloHTTP = true;
        descripcionError = ME.message;
        xb = []; xt = [];
    end

    % Se aceptan solo muestras numericas y los canales completos.
    if ~falloHTTP && ~isempty(xb) && numel(xb)==numel(xt)
        validas = isfinite(xb) & isfinite(xt);
        xb = xb(validas); xt = xt(validas);
    else
        xb = []; xt = [];
    end

    % No procesar dos lotes RAW exactamente iguales de mas de cuatro muestras.
    % Nota: sin marcas de tiempo propias de MR3 no podemos GARANTIZAR frescura.
    if numel(xb)>4 && isequal(xb,ultimoB) && isequal(xt,ultimoT)
        xb = []; xt = [];
    end

    if isempty(xb)
        if toc(ultimoPaquete) >= limiteSinDatos
            if ~aviso
                if falloHTTP
                    fprintf(2,'ERROR HTTP: %s\n',descripcionError);
                else
                    fprintf(2,'SIN MUESTRAS NUEVAS Y VALIDAS DE AMBOS CANALES.\n');
                end
                aviso = true;
            end
            estado = int32(-1);
            falloBloqueado = true;
            listo = false;
            if ~isempty(callback)
                callback(estado,modo,'',NaN,NaN,toc(relojGlobal));
            end
        end
        pause(0.005);
        continue;
    end

    ultimoB = xb;
    ultimoT = xt;
    ultimoPaquete = tic;
    aviso = false;

    % Rectificar y aplicar la media movil causal a CADA muestra nueva.
    for i = 1:numel(xb)
        if strcmpi(modoSenal,'RAW')
            rB = abs(xb(i)-cal.offsetF);
            rT = abs(xt(i)-cal.offsetE);
        else
            rB = max(0,xb(i));
            rT = max(0,xt(i));
        end
        sumaB = sumaB-bufferB(pos)+rB;
        sumaT = sumaT-bufferT(pos)+rT;
        bufferB(pos) = rB;
        bufferT(pos) = rT;
        muestrasEnBuffer = min(muestrasEnBuffer+1,N);
        envB = sumaB/muestrasEnBuffer;
        envT = sumaT/muestrasEnBuffer;
        pos = mod(pos,N)+1;

        % Histeresis INDIVIDUAL con ON/OFF de la calibracion real.
        if onB
            onB = envB > cal.umbralF_off;
        else
            onB = envB >= cal.umbralF;
        end
        if onT
            onT = envT > cal.umbralE_off;
        else
            onT = envT >= cal.umbralE;
        end

        % Cocontraccion MAS FLEXIBLE: dos umbrales intermedios.
        % Tambien tiene histeresis para no parpadear entre estados.
        if coON
            coON = envB > cal.umbralF_off && envT > cal.umbralE_off;
        else
            coON = envB >= umbralCoB && envT >= umbralCoT;
        end
    end

    % No interpretar gestos antes de completar la primera ventana del filtro.
    if muestrasEnBuffer < N
        continue;
    end

    % El estado 3 tiene PRIORIDAD cuando ambos musculos estan activos.
    if coON
        nuevo = int32(3);
    else
        nuevo = int32(double(onB)+2*double(onT));
    end
    ahora = toc(relojGlobal);
    orden = '';

    if nuevo ~= estado
        estado = nuevo;
        desdeEstado = ahora;
        fprintf('[%7.2f s] EMG=%d (%s) | B=%.2f T=%.2f\n', ...
            ahora,estado,nombreEstado(estado),envB,envT);
    end

    % Para permitir un NUEVO gesto, hay que estar realmente en reposo.
    % No basta con perder brevemente la coincidencia entre ambos musculos.
    reposoReal = estado==0 && envB<=cal.umbralF_off && ...
                 envT<=cal.umbralE_off;
    if reposoReal
        if isnan(desdeReposo)
            desdeReposo = ahora;
        end
        if ~falloBloqueado && ahora-desdeReposo >= tiempoReposo
            listo = true;
        end
    else
        desdeReposo = NaN;
    end

    % Mismo protocolo que MyoFranka_2_Prueba_ROS_SIM2:
    % seleccionar con un musculo, volver a reposo y confirmar con AMBOS.
    if ~falloBloqueado && listo && isfinite(desdeEstado)
        permanencia = ahora-desdeEstado;
        if estado==3 && permanencia>=tiempoCo
            orden = 'INICIAR_CICLO';
            listo = false;
        elseif estado==1 && permanencia>=tiempoIndividual
            modo = int32(1); % IDA
            orden = 'SELECCIONAR_IDA';
            listo = false;
        elseif estado==2 && permanencia>=tiempoIndividual
            modo = int32(2); % VUELTA
            orden = 'SELECCIONAR_VUELTA';
            listo = false;
        end
    end

    if ~isempty(orden)
        fprintf('>>> ORDEN: %s | SELECCION=%s\n',orden,nombreModo(modo));
    end
    if toc(relojPantalla)>=0.5
        fprintf('SELECCION=%s | EMG=%d | Biceps=%.2f Triceps=%.2f | LISTO=%d\n', ...
            nombreModo(modo),estado,envB,envT,listo);
        if falloBloqueado
            fprintf(2,'BLOQUEADO: reinicia tras comprobar MR3.\n');
        end
        relojPantalla = tic;
    end

    % Paso 3: enviar el estado y, si corresponde, un unico evento ROS 2.
    if ~isempty(callback)
        estadoSeguro = estado;
        if falloBloqueado, estadoSeguro = int32(-1); end
        callback(estadoSeguro,modo,orden,envB,envT,ahora);
    end
end
end

%% FUNCIONES LOCALES
function [b,t] = extraerCanales(paquete,ib,it)
b = []; t = [];
if ~isstruct(paquete) || ~isfield(paquete,'channels') || ...
        ~isstruct(paquete.channels)
    return;
end
canales = paquete.channels;
for k = 1:numel(canales)
    if ~all(isfield(canales(k),{'index','samples'})) || ...
            ~isnumeric(canales(k).samples)
        continue;
    end
    if double(canales(k).index)==ib
        b = double(canales(k).samples(:));
    elseif double(canales(k).index)==it
        t = double(canales(k).samples(:));
    end
end
end

function nombre = nombreEstado(estado)
switch double(estado)
    case 0, nombre='REPOSO';
    case 1, nombre='BICEPS';
    case 2, nombre='TRICEPS';
    case 3, nombre='COCONTRACCION';
    otherwise, nombre='ERROR';
end
end

function nombre = nombreModo(modo)
switch double(modo)
    case 1, nombre='IDA';
    case 2, nombre='VUELTA';
    otherwise, nombre='SIN SELECCION';
end
end
