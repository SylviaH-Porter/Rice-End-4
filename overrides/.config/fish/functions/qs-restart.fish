function qs-restart
     pkill -f "qs -c ii"; sleep 0.3; setsid -f qs -c ii >/dev/null 2>&1; 
end
