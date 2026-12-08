function qs-restart
     pkill -f "qs -c end4-pC"; sleep 0.3; setsid -f qs -c end4-pC >/dev/null 2>&1; 
end
