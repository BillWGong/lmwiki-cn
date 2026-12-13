import { useEffect, useState } from 'react';
import {
  App,
  Button,
  Form,
  Input,
  Modal,
  Popconfirm,
  Select,
  Space,
  Switch,
  Table,
} from 'antd';
import {
  api,
  type Announcement,
  type AnnouncementFrequency,
  type AnnouncementKind,
} from '../api';

type FormValues = Omit<Announcement, 'id'>;

export default function Announcements() {
  const { message } = App.useApp();
  const [rows, setRows] = useState<Announcement[]>([]);
  const [loading, setLoading] = useState(false);
  const [open, setOpen] = useState(false);
  const [editing, setEditing] = useState<Announcement | null>(null);
  const [form] = Form.useForm<FormValues>();

  const load = async () => {
    setLoading(true);
    try {
      setRows(await api.announcements.list());
    } catch (reason) {
      message.error((reason as Error).message);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  const openCreate = () => {
    setEditing(null);
    form.setFieldsValue({
      title: '',
      body: '',
      kind: 'notice',
      enabled: true,
      starts_at: null,
      ends_at: null,
      frequency: 'once',
      min_version: null,
      max_version: null,
    });
    setOpen(true);
  };

  const openEdit = (row: Announcement) => {
    setEditing(row);
    form.setFieldsValue(row);
    setOpen(true);
  };

  const submit = async () => {
    const values = await form.validateFields();
    const body: FormValues = {
      ...values,
      starts_at: values.starts_at || null,
      ends_at: values.ends_at || null,
      min_version: values.min_version || null,
      max_version: values.max_version || null,
    };
    try {
      if (editing) {
        await api.announcements.update(editing.id, body);
        message.success('公告已更新');
      } else {
        await api.announcements.create(body);
        message.success('公告已创建');
      }
      setOpen(false);
      await load();
    } catch (reason) {
      message.error((reason as Error).message);
    }
  };

  return (
    <>
      <Space style={{ marginBottom: 16 }}>
        <Button type="primary" onClick={openCreate}>
          新建公告
        </Button>
        <Button onClick={() => void load()}>刷新</Button>
      </Space>
      <Table
        rowKey="id"
        loading={loading}
        dataSource={rows}
        pagination={false}
        columns={[
          { title: '标题', dataIndex: 'title' },
          { title: '类型', dataIndex: 'kind', width: 110 },
          { title: '频率', dataIndex: 'frequency', width: 110 },
          {
            title: '启用',
            dataIndex: 'enabled',
            width: 80,
            render: (value: boolean) => (value ? '是' : '否'),
          },
          {
            title: '操作',
            width: 140,
            render: (_, row: Announcement) => (
              <Space>
                <Button size="small" onClick={() => openEdit(row)}>
                  编辑
                </Button>
                <Popconfirm
                  title="删除这条公告？"
                  onConfirm={async () => {
                    try {
                      await api.announcements.remove(row.id);
                      await load();
                    } catch (reason) {
                      message.error((reason as Error).message);
                    }
                  }}
                >
                  <Button size="small" danger>
                    删除
                  </Button>
                </Popconfirm>
              </Space>
            ),
          },
        ]}
      />
      <Modal
        title={editing ? '编辑公告' : '新建公告'}
        open={open}
        width={640}
        onCancel={() => setOpen(false)}
        onOk={() => void submit()}
        destroyOnClose
      >
        <Form form={form} layout="vertical">
          <Form.Item name="title" label="标题" rules={[{ required: true }]}>
            <Input maxLength={120} />
          </Form.Item>
          <Form.Item name="body" label="正文（Markdown 子集）">
            <Input.TextArea rows={5} maxLength={4000} />
          </Form.Item>
          <Form.Item name="kind" label="类型" rules={[{ required: true }]}>
            <Select<AnnouncementKind>
              options={[
                { value: 'notice', label: '普通通知' },
                { value: 'maintenance', label: '维护通知' },
                { value: 'urgent', label: '紧急消息' },
                { value: 'update', label: '更新提示' },
              ]}
            />
          </Form.Item>
          <Form.Item name="frequency" label="展示频率" rules={[{ required: true }]}>
            <Select<AnnouncementFrequency>
              options={[
                { value: 'once', label: '仅一次' },
                { value: 'daily', label: '每日一次' },
                { value: 'launch', label: '每次冷启动' },
                { value: 'always', label: '常驻公告' },
              ]}
            />
          </Form.Item>
          <Form.Item name="enabled" label="启用" valuePropName="checked">
            <Switch />
          </Form.Item>
          <Form.Item name="min_version" label="最低版本（可空）">
            <Input placeholder="0.1.0" />
          </Form.Item>
          <Form.Item name="max_version" label="最高版本（可空）">
            <Input placeholder="0.2.0" />
          </Form.Item>
          <Form.Item name="starts_at" label="开始时间（UTC ISO，可空）">
            <Input placeholder="2026-12-13T00:00:00+00:00" />
          </Form.Item>
          <Form.Item name="ends_at" label="结束时间（UTC ISO，可空）">
            <Input placeholder="2026-12-20T00:00:00+00:00" />
          </Form.Item>
        </Form>
      </Modal>
    </>
  );
}
