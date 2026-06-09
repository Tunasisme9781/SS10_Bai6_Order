CREATE SCHEMA ss10_bai6;
CREATE TABLE ss10_bai6.products (
                                    pro_id CHAR(10) PRIMARY KEY,
                                    pro_name VARCHAR(100) NOT NULL,
                                    pro_stock int NOT NULL
);

CREATE TABLE ss10_bai6.orders (
                                  or_id CHAR(10) PRIMARY KEY,
                                  pro_id CHAR(10) REFERENCES ss10_bai6.products(pro_id) NOT NULL,
                                  quantity INT NOT NULL,
                                  order_status BOOLEAN DEFAULT TRUE
);

-- Dữ liệu mẫu bảng products
INSERT INTO ss10_bai6.products (pro_id, pro_name, pro_stock)
VALUES
    ('P001', 'Laptop Dell', 50),
    ('P002', 'Laptop HP', 30),
    ('P003', 'Chuot Logitech', 120),
    ('P004', 'Ban Phim Co', 80),
    ('P005', 'Man Hinh Samsung', 25),
    ('P006', 'Tai Nghe Sony', 60),
    ('P007', 'USB 32GB', 200),
    ('P008', 'O Cung SSD 1TB', 40),
    ('P009', 'Webcam Logitech', 15),
    ('P010', 'May In Canon', 10);

-- Dữ liệu mẫu bảng orders
INSERT INTO ss10_bai6.orders (or_id, pro_id, quantity, order_status)
VALUES
    ('O001', 'P001', 2, true),
    ('O002', 'P002', 1, true),
    ('O003', 'P003', 10, true),
    ('O004', 'P004', 5, false),
    ('O005', 'P005', 2, true),
    ('O006', 'P006', 20, true),
    ('O007', 'P007', 50, false),
    ('O008', 'P008', 3, true),
    ('O009', 'P001', 1, true),
    ('O010', 'P010', 2, false);

-- PHẦN 1: Khi tạo đơn hàng mới: giảm tồn kho theo số lượng

--tạo hàm kiểm tra giá
CREATE OR REPLACE FUNCTION trigger_before_insert()
    RETURNS TRIGGER AS
$$
declare v_stock int;
begin
    IF NEW.quantity <= 0 THEN
        RAISE EXCEPTION 'số lượng sản phẩm không hợp lệ';
    end if;

    select pro_stock into v_stock from ss10_bai6.products where pro_id = new.pro_id;
    if not FOUND then
        raise exception 'Mã sản phẩm không tồn tại';
    end if;
 IF NEW.quantity > v_stock THEN
        RAISE EXCEPTION 'số lượng sản phẩm tồn kho không đủ';
    end if;
    RETURN NEW;
end;
$$ LANGUAGE plpgsql;
--tạo trigger thực thi hàm
CREATE OR REPLACE TRIGGER before_insert_order
    BEFORE INSERT
    ON ss10_bai6.orders
    FOR EACH ROW
EXECUTE FUNCTION trigger_before_insert();
--test giá < 0
insert into ss10_bai6.orders  values
    ('0011','P001', -10, true);

--tạo bảng product_logs để lưu lại lịch sử thao tác
create table ss10_bai6.products_log(
                             log_id char(10) ,
                             log_pro_id char(10),
                             log_action varchar(50),
                             old_stock decimal(10,2),
                             new_stock decimal(10,2),
                             log_time date default current_date

);
-- tạo function thêm
CREATE OR REPLACE FUNCTION trigger_after_insert()
    RETURNS TRIGGER AS
$$
declare
    v_old_stock int;
    v_new_stock int;
BEGIN
    select pro_stock into v_old_stock from ss10_bai6.products where pro_id = new.pro_id;
    UPDATE ss10_bai6.products
    SET pro_stock = pro_stock - new.quantity
    where products.pro_id = new.pro_id;
    select pro_stock into v_new_stock from ss10_bai6.products where pro_id = new.pro_id;
    insert into ss10_bai6.products_log values
        (new.or_id,new.pro_id,'INSERT',v_old_stock,v_new_stock);
    return new;
END;
$$ LANGUAGE plpgsql;
--tạo trigger thêm
CREATE OR REPLACE TRIGGER after_insert_product
    AFTER INSERT
    ON ss10_bai6.orders
    FOR EACH ROW
EXECUTE FUNCTION trigger_after_insert();
insert into ss10_bai6.orders
values('0013','P002', 10, true);
select *from ss10_bai6.products_log;

-- PHẦN 2:Khi chỉnh sửa đơn hàng điều chỉnh tồn kho theo sự thay đổi số lượng
create or replace function trigger_update()
    returns trigger as
$$
declare
    v_stock int;


begin
    if not exists(select 1 from ss10_bai6.orders where or_id = new.or_id) then
        raise exception 'Lỗi mã đơn hàng';
    end if;
    select pro_stock into v_stock from ss10_bai6.products where pro_id = old.pro_id;
    if v_stock is null then
        raise exception 'Sản phẩm không tồn tại';
    end if;
    if (v_stock+old.quantity) < new.quantity then
        raise exception 'Lượng tồn kho không đủ để cung cấp sản phẩm';
    end if;
    UPDATE ss10_bai6.products
    SET pro_stock = pro_stock + old.quantity - new.quantity
    where pro_id = old.pro_id;
    insert into ss10_bai6.products_log(log_id, log_pro_id, log_action, old_stock, new_stock)  values
        (new.or_id,new.pro_id,'UPDATE',v_stock,(v_stock + OLD.quantity - NEW.quantity));
    return new;

end;
$$ language plpgsql;
CREATE OR REPLACE TRIGGER update_order
    AFTER UPDATE
    ON ss10_bai6.orders
    FOR EACH ROW
EXECUTE FUNCTION trigger_update();
update ss10_bai6.orders
set quantity = 125
where orders.or_id = 'O020';
select * from ss10_bai6.orders where or_id = 'O004';
select * from ss10_bai6.products where pro_id = 'P004';
select *from ss10_bai6.products_log;

--Phần 3: Khi hủy/xóa đơn hàng: trả lại tồn kho tương ứng

create or replace function trigger_delete()
    returns trigger as
$$
declare
    v_stock int;
begin

    select pro_stock into v_stock from ss10_bai6.products where pro_id = old.pro_id;
    if v_stock is null then
        raise exception 'Sản phẩm không tồn tại';
    end if;

    UPDATE ss10_bai6.products
    SET pro_stock = pro_stock + old.quantity
    where pro_id = old.pro_id;
    insert into ss10_bai6.products_log(log_id, log_pro_id, log_action, old_stock, new_stock)  values
        (old.or_id,old.pro_id,'DELETE',v_stock,(v_stock + OLD.quantity));
    return old;

end;
$$ language plpgsql;
CREATE OR REPLACE TRIGGER delete_order
    AFTER delete
    ON ss10_bai6.orders
    FOR EACH ROW
EXECUTE FUNCTION trigger_delete();

delete  from ss10_bai6.orders where orders.or_id = 'O007';
select * from ss10_bai6.orders where or_id = 'O007';
select * from ss10_bai6.products where pro_id = 'P007';
select *from ss10_bai6.products_log;
