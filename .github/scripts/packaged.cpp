// Exercise all three production outputs using only the portable host's public UI.
#define wmain integration_main
#include "../../tests/notepad.cpp"
#undef wmain

int wmain(int argc, wchar_t** argv) {
    try {
        const bool reject = argc == 5 && std::wstring_view(argv[4]) == L"reject";
        check(argc == 4 || reject, "Expected a portable host, a fixture and its expected output directory.");
        const auto exe = std::filesystem::absolute(argv[1]);
        const auto doc = std::filesystem::absolute(argv[2]);
        const auto folder = std::filesystem::absolute(argv[3]);
        check(std::filesystem::exists(exe.parent_path() / L"doLocalConf.xml"), "Expected portable mode.");
        PrivateDesktop desktop;
        check(desktop.handle && SetThreadDesktop(desktop.handle), "Private desktop unavailable.");
        STARTUPINFOW startup{};
        startup.cb = sizeof(startup);
        startup.lpDesktop = desktop.name.data();
        auto args = L"\"" + exe.native() + L"\" -multiInst -nosession \"" + doc.native() + L"\"";
        Child child;
        check(CreateProcessW(exe.c_str(), args.data(), nullptr, nullptr, FALSE, 0, nullptr,
                             exe.parent_path().c_str(), &startup, &child.info), "Portable host failed.");
        monitoredPid = child.info.dwProcessId;
        HWND window{};
        if (reject) {
            const auto message = readFile(folder / L"expected.error");
            const std::wstring reason(message.begin(), message.end());
            HWND dialog{};
            wait([&] {
                dialog = topWindow(monitoredPid, L"DocxReader");
                return dialog && title(dialog) == L"DocxReader" &&
                       FindWindowExW(dialog, nullptr, L"Static", reason.c_str());
            }, "Expected rejection dialog for this input.");
            PostMessageW(dialog, WM_CLOSE, 0, 0);
            wait([&] { return !IsWindow(dialog); }, "Could not acknowledge rejection.");
            window = topWindow(monitoredPid, L"Notepad++");
            check(window && !title(window).starts_with(doc.filename().native()), "Rejected preview was retained.");
        } else {
            const auto expected = readFile(folder / L"expected.preview");
            HWND view{};
            wait([&] {
                window = topWindow(monitoredPid, L"Notepad++");
                if (!window || !title(window).starts_with(doc.filename().native())) return false;
                view = editor(window);
                return send(view, SCI_GETREADONLY) && !send(view, SCI_GETMODIFY) &&
                       send(view, SCI_GETLENGTH) == static_cast<LRESULT>(expected.size());
            }, "Expected read-only preview did not appear.");
            for (size_t i = 0; i < expected.size(); ++i)
                check(static_cast<char>(send(view, SCI_GETCHARAT, i)) == expected[i], "Preview bytes differ.");
            const auto menu = findMenu(GetMenu(window), L"DocxReader");
            for (const bool markdown : {false, true}) {
                const auto caption = markdown ? L"Export as Markdown" : L"Export as TXT";
                const auto path = folder / (markdown ? L"packed.md" : L"packed.txt");
                choose(window, monitoredPid, menuItem(menu, caption), caption, path);
                wait([&] { return std::filesystem::exists(path); }, "Packaged DLL export missing.");
            }
        }
        PostMessageW(window, WM_CLOSE, 0, 0);
        DWORD status{};
        check(WaitForSingleObject(child.info.hProcess, 12000) == WAIT_OBJECT_0 &&
              GetExitCodeProcess(child.info.hProcess, &status) && !status, "Portable host exit failed.");
        return 0;
    } catch (const std::exception& e) {
        std::cerr << e.what() << '\n';
        return 1;
    }
}


