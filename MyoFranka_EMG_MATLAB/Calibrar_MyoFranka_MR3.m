function Calibrar_MyoFranka_MR3()

%===== CALIBRACION FINALIZADA =====
%Flexor: reposo=2.074, referencia=230.817, ON=47.823, OFF=24.949
%Extensor: reposo=6.879, referencia=178.992, ON=58.513, OFF=32.696


% Calibracion de dos canales EMG Noraxon MR3 por HTTP.
% NO publica a ROS 2 ni mueve el robot.
% Requiere que GET /samples devuelva channels(k).index y .samples.

%% 1. CONFIGURACION
ipMR3 = "192.168.1.127";
puerto = 9220;
modoSenal = "RAW";      % "RAW" o "ENV" (confirmar en MR3)
Fs = 1500;              % Frecuencia REAL de muestras por canal
ventanaSeg = 0.10;     % Media movil causal de 100 ms
indiceFlexor = [];     % Dejar vacio SOLO si hay exactamente dos canales
indiceExtensor = [];

url = "http://" + ipMR3 + ":" + string(puerto) + "/samples";
opts = weboptions("Timeout", 2, "ContentType", "json");
N = max(1, round(ventanaSeg * Fs));

%% 2. COMPROBAR HTTP E IDENTIFICAR CANALES
fprintf('Conectando con MR3: %s\n', url);
try
    paquete = webread(url, opts);
catch ME
    error('No se puede leer MR3 por HTTP: %s', ME.message);
end
if ~isstruct(paquete) || ~isfield(paquete, 'channels') || ...
        ~isstruct(paquete.channels) || numel(paquete.channels) < 2
    error('MR3 no devuelve al menos 2 canales en channels.');
end
canales = paquete.channels;
for k = 1:numel(canales)
    if ~isfield(canales(k),'index') || ~isfield(canales(k),'samples')
        error('Faltan los campos index/samples en el canal %d.', k);
    end
    fprintf('Posicion %d, index %g, muestras %d\n', ...
        k, double(canales(k).index), numel(canales(k).samples));
end
if isempty(indiceFlexor) || isempty(indiceExtensor)
    if numel(canales) ~= 2
        error('Hay mas de 2 canales: indica indiceFlexor e indiceExtensor.');
    end
    indiceFlexor = double(canales(1).index);
    indiceExtensor = double(canales(2).index);
end
if indiceFlexor == indiceExtensor
    error('Flexor y extensor no pueden compartir el mismo indice.');
end

fprintf('\nIMPORTANTE: confirma que el primer canal es FLEXOR y el segundo EXTENSOR.\n');
fprintf('Calibracion: 5 s reposo, 3 contracciones de flexor y 3 de extensor.\n');
fprintf('Solo pruebas de EMG; no se enviaran movimientos al robot.\n\n');

%% 3. REPOSO: OFFSET Y RUIDO
fprintf('REPOSO: relaja ambos musculos durante 5 segundos.\n');
[reposoF, reposoE] = recoger(url, opts, indiceFlexor, indiceExtensor, 5);

switch upper(modoSenal)
    case "RAW"
        offsetF = mean(reposoF);
        offsetE = mean(reposoE);
    case "ENV"
        offsetF = 0;
        offsetE = 0;
    otherwise
        error('modoSenal debe ser RAW o ENV.');
end

[envReposoF, envReposoE] = envolventes(reposoF, reposoE, ...
    modoSenal, offsetF, offsetE, N);
baseF = percentilLocal(envReposoF, 95);
baseE = percentilLocal(envReposoE, 95);
ruidoF = percentilLocal(envReposoF, 99);
ruidoE = percentilLocal(envReposoE, 99);

%% 4. CONTRACCIONES DE REFERENCIA: TRES REPETICIONES
refF = zeros(3,1);
refE = zeros(3,1);
actividadCruzadaF = zeros(3,1); % Flexor durante contraccion del extensor
actividadCruzadaE = zeros(3,1); % Extensor durante contraccion del flexor

for r = 1:3
    fprintf('\nDESCANSO %d/3: relaja los musculos 1 segundo.\n',r);
    recoger(url, opts, indiceFlexor, indiceExtensor, 1);
    fprintf('FLEXOR %d/3: contrae SOLO el flexor durante 2 segundos.\n',r);
    [f,e] = recoger(url, opts, indiceFlexor, indiceExtensor, 2);
    [fEnv,eEnv] = envolventes(f,e,modoSenal,offsetF,offsetE,N);
    refF(r) = percentilLocal(fEnv, 95);
    actividadCruzadaE(r) = percentilLocal(eEnv, 95);
end

for r = 1:3
    fprintf('\nDESCANSO %d/3: relaja los musculos 1 segundo.\n',r);
    recoger(url, opts, indiceFlexor, indiceExtensor, 1);
    fprintf('EXTENSOR %d/3: contrae SOLO el extensor durante 2 segundos.\n',r);
    [f,e] = recoger(url, opts, indiceFlexor, indiceExtensor, 2);
    [fEnv,eEnv] = envolventes(f,e,modoSenal,offsetF,offsetE,N);
    refE(r) = percentilLocal(eEnv, 95);
    actividadCruzadaF(r) = percentilLocal(fEnv, 95);
end

%% 5. UMBRALES PERSONALIZADOS + HISTERESIS
% Mediana de 3 referencias: reduce efecto de una repeticion atipica.
referenciaF = median(refF);
referenciaE = median(refE);
if ~isfinite(referenciaF) || ~isfinite(referenciaE) || ...
        referenciaF <= baseF || referenciaE <= baseE
    error('Calibracion no valida: actividad demasiado baja. Revisa los canales.');
end

% Umbrales altos: porcentaje de la amplitud por encima del reposo,
% pero nunca por debajo de un margen respecto al ruido en reposo.
umbralF = max(baseF + 0.20*(referenciaF - baseF), 1.10*ruidoF);
umbralE = max(baseE + 0.30*(referenciaE - baseE), 1.10*ruidoE);

% Umbrales bajos: permiten mantener el estado hasta bajar lo suficiente.
umbralF_off = max(baseF + 0.10*(referenciaF - baseF), baseF);
umbralE_off = max(baseE + 0.15*(referenciaE - baseE), baseE);

if umbralF >= referenciaF || umbralE >= referenciaE || ...
        umbralF_off >= umbralF || umbralE_off >= umbralE
    error('Ruido alto o contracciones insuficientes. Repite la calibracion.');
end

if median(actividadCruzadaE) >= umbralE || ...
        median(actividadCruzadaF) >= umbralF
    warning(['Se detecta activacion cruzada de los dos canales. ' ...
        'Revisa electrodos y umbrales antes de controlar el robot.']);
end

%% 6. GUARDAR PARA EL PROGRAMA ROS 2
calibracion = struct();
calibracion.url = url;
calibracion.modoSenal = modoSenal;
calibracion.Fs = Fs;
calibracion.ventanaSeg = ventanaSeg;
calibracion.indiceFlexor = indiceFlexor;
calibracion.indiceExtensor = indiceExtensor;
calibracion.offsetF = offsetF;
calibracion.offsetE = offsetE;
calibracion.baseF = baseF;
calibracion.baseE = baseE;
calibracion.referenciaF = referenciaF;
calibracion.referenciaE = referenciaE;
calibracion.umbralF = umbralF;
calibracion.umbralE = umbralE;
calibracion.umbralF_off = umbralF_off;
calibracion.umbralE_off = umbralE_off;
calibracion.repeticionesF = refF;
calibracion.repeticionesE = refE;
calibracion.fecha = datestr(now);

carpeta = fileparts(mfilename('fullpath'));
archivoCal = fullfile(carpeta, 'calibracion_MyoFranka.mat');
save(archivoCal,'calibracion');
fprintf('\n===== CALIBRACION FINALIZADA =====\n');
fprintf('Flexor: reposo=%.3f, referencia=%.3f, ON=%.3f, OFF=%.3f\n', ...
    baseF, referenciaF, umbralF, umbralF_off);
fprintf('Extensor: reposo=%.3f, referencia=%.3f, ON=%.3f, OFF=%.3f\n', ...
    baseE, referenciaE, umbralE, umbralE_off);
fprintf('Guardado: %s\n', archivoCal);
end

function [f,e] = recoger(url, opts, idxF, idxE, duracion)
% Consulta HTTP durante duracion segundos. No pausa ni dibuja graficas.
% Nota: requiere que MR3 entregue lotes nuevos y sincronizados.
f = zeros(0,1);
e = zeros(0,1);
inicio = tic;
while toc(inicio) < duracion
    paquete = webread(url, opts);
    if ~isstruct(paquete) || ~isfield(paquete,'channels')
        error('Respuesta HTTP sin campo channels.');
    end
    cf = [];
    ce = [];
    for k = 1:numel(paquete.channels)
        canal = paquete.channels(k);
        if ~isfield(canal,'index') || ~isfield(canal,'samples')
            continue;
        end
        if double(canal.index) == idxF
            cf = double(canal.samples(:));
        elseif double(canal.index) == idxE
            ce = double(canal.samples(:));
        end
    end
    if isempty(cf) && isempty(ce)
        continue;
    end
    if numel(cf) ~= numel(ce)
        error('MR3 devuelve diferente numero de muestras en ambos canales.');
    end
    validas = isfinite(cf) & isfinite(ce);
    f = [f; cf(validas)]; %#ok<AGROW>
    e = [e; ce(validas)]; %#ok<AGROW>
end
if numel(f) < 100 || numel(e) < 100
    error('Se recibieron pocas muestras. Comprueba HTTP y Measure en MR3.');
end
end

function [a,b] = envolventes(f,e,modo,offsetF,offsetE,N)
% ENV no se rectifica de nuevo; RAW se centra y rectifica.
if upper(modo) == "RAW"
    f = abs(f-offsetF);
    e = abs(e-offsetE);
else
    f = max(0,f);
    e = max(0,e);
end
% [N-1 0] = ventana estrictamente causal, sin muestras futuras.
a = movmean(f, [N-1, 0]);
b = movmean(e, [N-1, 0]);
end

function valor = percentilLocal(x, porcentaje)
% Percentil calculado sin Statistics and Machine Learning Toolbox.
x = sort(x(isfinite(x)));
if isempty(x)
    error('No existen muestras validas para calcular el percentil.');
end
p = 1 + (numel(x)-1)*porcentaje/100;
a = floor(p);
b = ceil(p);
valor = x(a) + (p-a)*(x(b)-x(a));
end
