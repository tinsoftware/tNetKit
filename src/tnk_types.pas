{ tNetKit – kiểu dùng chung cho các công cụ chạy nền (giao diện & dòng lệnh): đẩy từng dòng kết quả ra ngoài
  (Emit) và cờ dừng (Stop). Không phụ thuộc LCL. }
unit tnk_types;

{$mode objfpc}{$H+}

interface

type
  { nhận một dòng kết quả – có thể gọi từ luồng nền: bên nhận tự lo khóa }
  TEmitProc = procedure(const S: string) of object;

implementation

end.
