"""Private, message-oriented Windows transport for the four InkTutor MCP tools.

Use raw bytes only (never pickle). The listener's DACL is limited to the current
user. The client checks the server user's SID before sending any study material.
"""
import _winapi as win
import ctypes as c
from ctypes import wintypes as w
from multiprocessing.connection import PipeConnection

kernel = c.WinDLL("kernel32", use_last_error=True)
security = c.WinDLL("advapi32", use_last_error=True)
kernel.LocalFree.argtypes = [c.c_void_p]
kernel.LocalFree.restype = c.c_void_p
kernel.CreateNamedPipeW.restype = w.HANDLE
kernel.CreateNamedPipeW.argtypes = [w.LPCWSTR] + [w.DWORD] * 6 + [c.c_void_p]
kernel.GetNamedPipeServerProcessId.argtypes = [w.HANDLE, c.POINTER(w.DWORD)]
security.OpenProcessToken.argtypes = [w.HANDLE, w.DWORD, c.POINTER(w.HANDLE)]
security.GetTokenInformation.argtypes = [w.HANDLE, c.c_int, c.c_void_p, w.DWORD, c.POINTER(w.DWORD)]
security.ConvertSidToStringSidW.argtypes = [c.c_void_p, c.POINTER(w.LPWSTR)]
security.ConvertStringSecurityDescriptorToSecurityDescriptorW.argtypes = [
    w.LPCWSTR, w.DWORD, c.POINTER(c.c_void_p), c.c_void_p]


class SecurityAttributes(c.Structure):
    _fields_ = [("size", w.DWORD), ("descriptor", c.c_void_p), ("inherit", w.BOOL)]


def check(ok):
    if not ok:
        raise c.WinError(c.get_last_error())


def user_sid(process):
    token, size, text = w.HANDLE(), w.DWORD(), w.LPWSTR()
    check(security.OpenProcessToken(process, 8, c.byref(token)))  # TOKEN_QUERY
    try:
        security.GetTokenInformation(token, 1, None, 0, c.byref(size))  # TokenUser
        check(0 < size.value <= 65536)
        data = c.create_string_buffer(size.value)
        check(security.GetTokenInformation(token, 1, data, len(data), c.byref(size)))
        check(security.ConvertSidToStringSidW(c.c_void_p.from_buffer(data), c.byref(text)))
        try:
            return text.value
        finally:
            kernel.LocalFree(text)
    finally:
        win.CloseHandle(token.value)


def address(client, code):
    return rf"\\.\pipe\InkSuite-{user_sid(win.GetCurrentProcess())}-{client}-{code}"


def create(path, first=False):
    sid = user_sid(win.GetCurrentProcess())
    sd = c.c_void_p()
    check(security.ConvertStringSecurityDescriptorToSecurityDescriptorW(
        f"D:P(A;;GA;;;{sid})", 1, c.byref(sd), None))
    try:
        attrs = SecurityAttributes(c.sizeof(SecurityAttributes), sd, False)
        flags = win.PIPE_ACCESS_DUPLEX | win.FILE_FLAG_OVERLAPPED
        if first:
            flags |= win.FILE_FLAG_FIRST_PIPE_INSTANCE
        mode = win.PIPE_TYPE_MESSAGE | win.PIPE_READMODE_MESSAGE | 8  # PIPE_REJECT_REMOTE_CLIENTS
        handle = kernel.CreateNamedPipeW(path, flags, mode, 2, 65536, 65536, 0, c.byref(attrs))
        check(handle != win.INVALID_HANDLE_VALUE)
        return PipeConnection(handle)
    finally:
        kernel.LocalFree(sd)


def connect(path):
    # Use anonymous impersonation level. No user privileges are delegated to the listener.
    flags = win.FILE_FLAG_OVERLAPPED | 0x100000  # SECURITY_SQOS_PRESENT | SECURITY_ANONYMOUS
    handle = win.CreateFile(path, win.GENERIC_READ | win.GENERIC_WRITE, 0, win.NULL,
                            win.OPEN_EXISTING, flags, win.NULL)
    try:
        pid = w.DWORD()
        check(kernel.GetNamedPipeServerProcessId(handle, c.byref(pid)))
        server = win.OpenProcess(0x1000, False, pid.value)  # PROCESS_QUERY_LIMITED_INFORMATION
        try:
            if user_sid(server) != user_sid(win.GetCurrentProcess()):
                raise PermissionError("Different Windows user")
        finally:
            win.CloseHandle(server)
        win.SetNamedPipeHandleState(handle, win.PIPE_READMODE_MESSAGE, None, None)
        return PipeConnection(handle)
    except Exception:
        win.CloseHandle(handle)
        raise


def read(peer, timeout, limit):
    if not peer.poll(timeout):
        raise TimeoutError()
    try:
        return peer.recv_bytes(limit)
    except EOFError:
        raise ValueError("Disconnected") from None


class Listener:
    def __init__(self, path):
        self.path = path
        self.waiting = create(path, first=True)

    def accept(self, timeout):
        peer = self.waiting
        try:
            operation = win.ConnectNamedPipe(peer.fileno(), overlapped=True)
        except OSError as exc:
            if exc.winerror != win.ERROR_PIPE_CONNECTED:
                raise
        else:
            if win.WaitForSingleObject(operation.event, int(1000 * timeout)) != win.WAIT_OBJECT_0:
                operation.cancel()
                operation.GetOverlappedResult(True)
                raise TimeoutError()
            _, error = operation.GetOverlappedResult(True)
            if error not in (0, win.ERROR_PIPE_CONNECTED):
                raise c.WinError(error)
        # Reserve the name continuously. A new sender waits for another explicit ink_next.
        self.waiting = create(self.path)
        return peer

    def close(self):
        self.waiting.close()
