# gdb_remote.py — сокет-сервер для удалённого управления GDB
# Загрузка: (gdb) source gdb_remote.py
# Клиент:   echo "bt" | nc localhost 9998

import gdb
import socket
import threading
import traceback

GDB_REMOTE_PORT = 9998
GDB_REMOTE_HOST = "127.0.0.1"

# Глобальный сокет — для закрытия при повторной загрузке
_gdb_remote_srv = globals().get("_gdb_remote_srv", None)

def _handle_client(conn, addr):
    """Обработка одного подключения."""
    print(f"[gdb_remote] клиент подключён: {addr}")
    buf = b""
    try:
        while True:
            data = conn.recv(4096)
            if not data:
                break
            buf += data
            # Обрабатываем построчно
            while b"\n" in buf:
                line, buf = buf.split(b"\n", 1)
                cmd = line.decode("utf-8", errors="replace").strip()
                if not cmd:
                    continue
                if cmd == "__quit__":
                    conn.sendall(b"[gdb_remote] bye\n")
                    return
                # Выполняем команду в потоке GDB
                result = _exec_in_gdb(cmd)
                # Отправляем результат с маркером конца
                resp = result.encode("utf-8")
                resp += b"\n__END__\n"
                conn.sendall(resp)
    except Exception as e:
        try:
            conn.sendall(
                f"[gdb_remote] ошибка: {e}\n".encode()
            )
        except:
            pass
    finally:
        conn.close()
        print(f"[gdb_remote] клиент отключён: {addr}")


def _exec_in_gdb(cmd):
    """Выполнить команду GDB из другого потока."""
    result_container = [None, None]
    def do_it():
        try:
            result_container[0] = gdb.execute(
                cmd, from_tty=False, to_string=True
            )
        except gdb.error as e:
            result_container[1] = str(e)
        except Exception as e:
            result_container[1] = traceback.format_exc()
    # gdb.post_event — безопасный способ выполнить код
    # в главном потоке GDB
    event = threading.Event()
    def wrapper():
        do_it()
        event.set()
    gdb.post_event(wrapper)
    event.wait(timeout=30)
    if result_container[1]:
        return f"[ошибка] {result_container[1]}"
    return result_container[0] or "(нет вывода)"


def _server_loop():
    """Основной цикл сервера."""
    global _gdb_remote_srv
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind((GDB_REMOTE_HOST, GDB_REMOTE_PORT))
    srv.listen(2)
    _gdb_remote_srv = srv
    print(
        f"[gdb_remote] слушаю {GDB_REMOTE_HOST}:"
        f"{GDB_REMOTE_PORT}"
    )
    while True:
        try:
            conn, addr = srv.accept()
        except OSError:
            # Сокет закрыт при перезагрузке скрипта
            break
        t = threading.Thread(
            target=_handle_client,
            args=(conn, addr),
            daemon=True,
        )
        t.start()


# Закрыть предыдущий сервер при повторном source
if _gdb_remote_srv is not None:
    try:
        _gdb_remote_srv.close()
    except OSError:
        pass
    print("[gdb_remote] предыдущий сервер остановлен")

_thread = threading.Thread(target=_server_loop, daemon=True)
_thread.start()
print(
    f"[gdb_remote] сервер запущен на порту {GDB_REMOTE_PORT}\n"
    f"[gdb_remote] используй: echo 'bt' | nc localhost "
    f"{GDB_REMOTE_PORT}"
)
