Objaw: działają dwa pody, pierwszy z działającą aplikacją Whoami do której jest dostęp oraz drugi, z błędem ErrImagePull.
Przyczyna: celowa zmiana tagu obrazu poda na nieistniejącą. Analiza sekcji "Events" po użyciu polecenia 'kubectl describe pod <nazwa_poda> -n apps'.
Naprawa: użycie polecenia 'git revert HEAD' oraz 'push' i powrót do prawidłowego tagu obrazu dla poda.
W ArgoCD zniknął niedziałający pod.
Co Cię zaskoczyło: zaszkoczyło mnie to że utworzył się drugi pod i tak długo jak nie był w pełni sprawny tak długo pierwotny pod działał i pozwalał na nieprzerwaną pracę usługi.
Co wykryłoby to szybciej: zapewne alerty, które odezwałby się w momencie jakiegokolwiek błędu. W obecnej sytuacji trzeba wszystko sprawdzać ręcznie.