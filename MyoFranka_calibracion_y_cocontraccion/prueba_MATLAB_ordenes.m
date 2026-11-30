% Prueba manual de la orden de ciclo en topics aislados.
% Requiere ROS Toolbox. No mide EMG ni controla directamente el hardware.
clear; clc;
nodo = ros2node('/myofranka_prueba_envio');
publicador = ros2publisher(nodo, '/myofranka_test/orden', 'std_msgs/String');
mensaje = ros2message(publicador);
pause(1); % tiempo de descubrimiento DDS
fprintf('Publicador de prueba conectado. Este topic no inicia el ciclo real.\n');
while true
    fprintf('\n1=Enviar INICIAR_CICLO de prueba  0=Terminar\n');
    seleccion = input('Elige: ');
    switch seleccion
        case 1, orden = 'INICIAR_CICLO';
        case 0, break;
        otherwise
            disp('Opcion no valida');
            continue;
    end
    mensaje.data = orden;
    send(publicador, mensaje);
    fprintf('Publicado en /myofranka_test/orden: %s\n', orden);
end
clear nodo publicador mensaje;
